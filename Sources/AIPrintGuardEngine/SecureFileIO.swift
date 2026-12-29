import CryptoKit
import Darwin
import Foundation

enum SecureFileIO {
    static func sha256Hex(ofRegularFile url: URL) throws -> String {
        let fd = try openRegularFile(forReading: url)
        defer { close(fd) }
        return try sha256Hex(readingFrom: fd)
    }

    static func copyRegularFile(from source: URL, to destination: URL) throws -> String {
        let readFD = try openRegularFile(forReading: source)
        defer { close(readFD) }
        let hash = try sha256Hex(readingFrom: readFD)
        lseek(readFD, 0, SEEK_SET)

        let writeFD = open(destination.path, O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW, 0o600)
        guard writeFD >= 0 else {
            throw posixIO("Could not create vault copy at \(destination.path)")
        }
        defer { close(writeFD) }

        var buffer = [UInt8](repeating: 0, count: 1024 * 1024)
        while true {
            let readCount = buffer.withUnsafeMutableBytes { raw -> Int in
                guard let base = raw.baseAddress else { return 0 }
                return read(readFD, base, raw.count)
            }
            if readCount < 0 {
                throw posixIO("Read failed for \(source.path)")
            }
            if readCount == 0 {
                break
            }
            var offset = 0
            while offset < readCount {
                let wrote = buffer.withUnsafeBytes { raw -> Int in
                    guard let base = raw.baseAddress else { return -1 }
                    return write(writeFD, base.advanced(by: offset), readCount - offset)
                }
                guard wrote > 0 else {
                    throw posixIO("Write failed for \(destination.path)")
                }
                offset += wrote
            }
        }
        return hash
    }

    static func writeRegularFile(_ data: Data, to destination: URL) throws {
        let parent = destination.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let writeFD = open(destination.path, O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW, 0o600)
        guard writeFD >= 0 else {
            throw posixIO("Could not write \(destination.path)")
        }
        defer { close(writeFD) }
        try data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var offset = 0
            while offset < raw.count {
                let wrote = write(writeFD, base.advanced(by: offset), raw.count - offset)
                guard wrote > 0 else {
                    throw posixIO("Write failed for \(destination.path)")
                }
                offset += wrote
            }
        }
    }

    static func removeRegularFile(at url: URL) throws {
        let fd = try openRegularFile(forReading: url)
        close(fd)
        guard unlink(url.path) == 0 else {
            throw posixIO("Could not remove \(url.path)")
        }
    }

    static func assertRegularFile(at url: URL) throws {
        _ = try openRegularFile(forReading: url)
    }

    private static func openRegularFile(forReading url: URL) throws -> Int32 {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW)
        guard fd >= 0 else {
            throw posixIO("Could not open \(url.path)")
        }
        var status = stat()
        guard fstat(fd, &status) == 0 else {
            close(fd)
            throw posixIO("Could not stat \(url.path)")
        }
        guard (status.st_mode & S_IFMT) == S_IFREG else {
            close(fd)
            throw AIPrintGuardError.io("Not a regular file: \(url.path)")
        }
        return fd
    }

    private static func sha256Hex(readingFrom fd: Int32) throws -> String {
        var hasher = SHA256()
        var buffer = [UInt8](repeating: 0, count: 1024 * 1024)
        while true {
            let readCount = buffer.withUnsafeMutableBytes { raw -> Int in
                guard let base = raw.baseAddress else { return 0 }
                return read(fd, base, raw.count)
            }
            if readCount < 0 {
                throw posixIO("Read failed")
            }
            if readCount == 0 {
                break
            }
            hasher.update(data: Data(buffer[0..<readCount]))
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func posixIO(_ message: String) -> AIPrintGuardError {
        .io(message)
    }
}