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
        let status: CCCryptorStatus = key.withUnsafeBytes { keyBuf -> CCCryptorStatus in
            iv.withUnsafeBytes { ivBuf -> CCCryptorStatus in
                data.withUnsafeBytes { inBuf -> CCCryptorStatus in
                    out.withUnsafeMutableBytes { outBuf -> CCCryptorStatus in
                        CCCrypt(
                            CCOperation(kCCDecrypt),
                            CCAlgorithm(kCCAlgorithmAES),
                            CCOptions(kCCOptionPKCS7Padding),
                            keyBuf.baseAddress, key.count,
                            ivBuf.baseAddress,
                            inBuf.baseAddress, data.count,
                            outBuf.baseAddress, outBuf.count,
                            &moved
                        )
                    }
                }
            }
        }
        // 0 == kCCSuccess / errSecSuccess
        guard status == 0 else { throw SagaDizeError.decryptionFailed }
        return out.prefix(moved)
    }
}
