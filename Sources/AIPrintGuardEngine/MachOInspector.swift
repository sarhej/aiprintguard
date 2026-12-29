import Foundation

public struct MachOInspection: Sendable, Equatable {
    public var path: String
    public var dylibs: [String]
    public var undefinedSymbols: [String]
}

public enum MachOInspector {
    public static func inspect(_ url: URL) throws -> MachOInspection {
        let data = try Data(contentsOf: url, options: [.mappedIfSafe])
        guard data.count >= 4 else {
            throw AIPrintGuardError.io("Not a Mach-O file: \(url.path)")
        }
        var dylibs: [String] = []
        var symbols: [String] = []
        try inspectSlices(data, dylibs: &dylibs, symbols: &symbols)
        return MachOInspection(
            path: url.path,
            dylibs: Array(Set(dylibs)).sorted(),
            undefinedSymbols: Array(Set(symbols)).sorted()
        )
    }

    public static func fingerprintCapabilities(
        in inspection: MachOInspection,
        pack: RulePack
    ) -> [String] {
        var hits: [String] = []
        for dylib in pack.capabilityDylibs {
            if inspection.dylibs.contains(where: { $0.contains(dylib) }) {
                hits.append(dylib)
            }
        }
        for symbol in pack.capabilitySymbols {
            if inspection.undefinedSymbols.contains(symbol) {
                hits.append(symbol)
            }
        }
        return hits
    }

    private static func inspectSlices(_ data: Data, dylibs: inout [String], symbols: inout [String]) throws {
        let magic = data.readUInt32BE(at: 0)
        if magic == 0xcafebabe || magic == 0xcafebabf {
            try inspectFat(data, swap: false, dylibs: &dylibs, symbols: &symbols)
            return
        }
        if magic == 0xbebafeca || magic == 0xbfbafeca {
            try inspectFat(data, swap: true, dylibs: &dylibs, symbols: &symbols)
            return
        }
        try inspectThin(data, dylibs: &dylibs, symbols: &symbols)
    }

    private static let maxFatArchCount = 64

    private static func inspectFat(
        _ data: Data,
        swap: Bool,
        dylibs: inout [String],
        symbols: inout [String]
    ) throws {
        guard data.count >= 8 else { return }
        let nfatRaw = swap ? data.readUInt32LE(at: 4) : data.readUInt32BE(at: 4)
        let nfat = min(Int(nfatRaw), maxFatArchCount)
        var offset = 8
        let magicBE = data.readUInt32BE(at: 0)
        let stride = magicBE == 0xcafebabf || magicBE == 0xbfbafeca ? 32 : 20
        for _ in 0..<nfat {
            guard offset + stride <= data.count else { break }
            let sliceOffset: Int
            let sliceSize: Int
            if stride == 32 {
                let offsetRaw = swap ? data.readUInt64LE(at: offset + 8) : data.readUInt64BE(at: offset + 8)
                let sizeRaw = swap ? data.readUInt64LE(at: offset + 16) : data.readUInt64BE(at: offset + 16)
                guard let parsedOffset = Int(exactly: offsetRaw),
                      let parsedSize = Int(exactly: sizeRaw),
                      parsedOffset >= 0,
                      parsedSize > 0,
                      sliceRangeFits(offset: parsedOffset, size: parsedSize, in: data.count) else {
                    offset += stride
                    continue
                }
                sliceOffset = parsedOffset
                sliceSize = parsedSize
            } else {
                let offsetRaw = UInt64(swap ? data.readUInt32LE(at: offset + 8) : data.readUInt32BE(at: offset + 8))
                let sizeRaw = UInt64(swap ? data.readUInt32LE(at: offset + 12) : data.readUInt32BE(at: offset + 12))
                guard let parsedOffset = Int(exactly: offsetRaw),
                      let parsedSize = Int(exactly: sizeRaw),
                      parsedOffset >= 0,
                      parsedSize > 0,
                      sliceRangeFits(offset: parsedOffset, size: parsedSize, in: data.count) else {
                    offset += stride
                    continue
                }
                sliceOffset = parsedOffset
                sliceSize = parsedSize
            }
            let slice = data.subdata(in: sliceOffset..<(sliceOffset + sliceSize))
            try inspectThin(slice, dylibs: &dylibs, symbols: &symbols)
            offset += stride
        }
    }

    private static func inspectThin(_ data: Data, dylibs: inout [String], symbols: inout [String]) throws {
        guard data.count >= 32 else { return }
        let magic = data.readUInt32LE(at: 0)
        let swap: Bool
        let is64: Bool
        switch magic {
        case 0xfeedfacf:
            swap = false
            is64 = true
        case 0xcffaedfe:
            swap = true
            is64 = true
        case 0xfeedface:
            swap = false
            is64 = false
        case 0xcefaedfe:
            swap = true
            is64 = false
        default:
            return
        }
        let ncmds = Int(readUInt32(data, at: 16, swap: swap))
        var offset = is64 ? 32 : 28
        var symoff = 0
        var nsyms = 0
        var stroff = 0
        var strsize = 0
        for _ in 0..<ncmds {
            guard offset + 8 <= data.count else { break }
            let cmd = readUInt32(data, at: offset, swap: swap)
            let cmdsize = Int(readUInt32(data, at: offset + 4, swap: swap))
            guard cmdsize >= 8, offset + cmdsize <= data.count else { break }
            if cmd == 0xc || cmd == 0x80000018 || cmd == 0x1f || cmd == 0x23 {
                let nameOffset = Int(readUInt32(data, at: offset + 8, swap: swap))
                if nameOffset < cmdsize {
                    let name = readCString(data, at: offset + nameOffset, limit: offset + cmdsize)
                    if !name.isEmpty {
                        dylibs.append(name)
                    }
                }
            } else if cmd == 0x2 {
                symoff = Int(readUInt32(data, at: offset + 8, swap: swap))
                nsyms = Int(readUInt32(data, at: offset + 12, swap: swap))
                stroff = Int(readUInt32(data, at: offset + 16, swap: swap))
                strsize = Int(readUInt32(data, at: offset + 20, swap: swap))
            }
            offset += cmdsize
        }
        guard nsyms > 0, symoff >= 0, stroff >= 0 else { return }
        let nlistSize = is64 ? 16 : 12
        for index in 0..<nsyms {
            let entry = symoff + index * nlistSize
            guard entry + nlistSize <= data.count else { break }
            let strx = Int(readUInt32(data, at: entry, swap: swap))
            let type = data[entry + 4]
            let nType = type & 0x0e
            let isUndefined = nType == 0
            guard isUndefined, strx > 0, stroff + strx < data.count, strx < strsize else { continue }
            let name = readCString(data, at: stroff + strx, limit: min(data.count, stroff + strsize))
            if !name.isEmpty {
                symbols.append(name)
            }
        }
    }

    private static func sliceRangeFits(offset: Int, size: Int, in total: Int) -> Bool {
        let (end, overflow) = offset.addingReportingOverflow(size)
        return !overflow && end <= total
    }

    private static func readUInt32(_ data: Data, at offset: Int, swap: Bool) -> UInt32 {
        swap ? data.readUInt32BE(at: offset) : data.readUInt32LE(at: offset)
    }

    private static func readCString(_ data: Data, at offset: Int, limit: Int) -> String {
        var end = offset
        while end < limit && data[end] != 0 {
            end += 1
        }
        return String(data: data.subdata(in: offset..<end), encoding: .utf8) ?? ""
    }
}

private extension Data {
    func readUInt32LE(at offset: Int) -> UInt32 {
        UInt32(self[offset])
            | UInt32(self[offset + 1]) << 8
            | UInt32(self[offset + 2]) << 16
            | UInt32(self[offset + 3]) << 24
    }

    func readUInt32BE(at offset: Int) -> UInt32 {
        UInt32(self[offset]) << 24
            | UInt32(self[offset + 1]) << 16
            | UInt32(self[offset + 2]) << 8
            | UInt32(self[offset + 3])
    }

    func readUInt64BE(at offset: Int) -> UInt64 {
        (UInt64(readUInt32BE(at: offset)) << 32) | UInt64(readUInt32BE(at: offset + 4))
    }

    func readUInt64LE(at offset: Int) -> UInt64 {
        UInt64(readUInt32LE(at: offset)) | (UInt64(readUInt32LE(at: offset + 4)) << 32)
    }
}
