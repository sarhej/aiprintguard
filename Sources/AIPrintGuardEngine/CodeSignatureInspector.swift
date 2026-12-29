import Foundation
import Security

public struct SignatureInspection: Sendable, Equatable {
    public var valid: Bool
    public var status: String
    public var signer: String?
}

public enum CodeSignatureInspector {
    public static func inspect(appURL: URL) -> SignatureInspection {
        var staticCode: SecStaticCode?
        let createStatus = SecStaticCodeCreateWithPath(appURL as CFURL, SecCSFlags(), &staticCode)
        guard createStatus == errSecSuccess, let staticCode else {
            return SignatureInspection(valid: false, status: "unsigned", signer: nil)
        }

        var info: CFDictionary?
        let infoStatus = SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info)
        var signer: String?
        if infoStatus == errSecSuccess, let dictionary = info as? [String: Any] {
            if let certificates = dictionary[kSecCodeInfoCertificates as String] as? [SecCertificate],
               let first = certificates.first {
                signer = SecCertificateCopySubjectSummary(first) as String?
            }
            if signer == nil, let team = dictionary[kSecCodeInfoTeamIdentifier as String] as? String {
                signer = team
            }
        }

        let validity = SecStaticCodeCheckValidity(staticCode, SecCSFlags(), nil)
        if validity == errSecSuccess {
            return SignatureInspection(valid: true, status: "valid", signer: signer)
        }
        if signer == nil {
            return SignatureInspection(valid: false, status: "unsigned", signer: nil)
        }
        return SignatureInspection(valid: false, status: "invalid", signer: signer)
    }
}
