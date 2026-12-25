import Foundation
import CommonCrypto

/// AES-256-CBC расшифровка xpub из .saga (CommonCrypto, т.к. CryptoKit не имеет CBC).
/// Порт эталонного ref_parse/saga_ref.py (decrypt_xpub).
enum AES {
    static func cbcDecrypt(_ data: Data, key: Data, iv: Data) throws -> Data {
        precondition(key.count == 32, "нужен 32-байтовый ключ")
        precondition(iv.count == 16, "нужен 16-байтовый IV")
        precondition(data.count % 16 == 0, "AES-CBC: данные кратны 16")

        var out = Data(count: data.count + 16)
        var moved = 0
        let status = out.withUnsafeMutableBytes { outBuf -> CCryptStatus in
            data.withUnsafeBytes { inBuf -> CCryptStatus in
                CCCrypt(
                    CCOperation(kCCDecrypt),
                    CCAlgorithm(kCCAlgorithmAES),
                    CCOptions(kCCOptionPKCS7Padding),
                    [UInt8](key), key.count,
                    [UInt8](iv),
                    inBuf.baseAddress, data.count,
                    outBuf.baseAddress, outBuf.count,
                    &moved
                )
            }
        }
        guard status == errSecSuccess else { throw SagaDizeError.decryptionFailed }
        return out.prefix(moved)
    }
}
