// Core Foundation's strings and dictionaries as classes on the Objective-C runtime SDK, used as
// SwiftKeychainWrapper and EhPanda use them: the keychain's class constants passed as
// `AnyObject`, dictionaries of optional keys bridged `as CFDictionary`, items added, found and
// wiped through the keychain functions, and the tag and error functions reading CF strings.
// Prints each check and stops with a nonzero status when any fails.
import Foundation
import Security
import MobileCoreServices

nonisolated(unsafe) var failures = 0
func check(_ condition: Bool, _ what: String) {
    print(condition ? "PASS \(what)" : "FAIL \(what)")
    if !condition { failures += 1 }
}

let SecClass: String = kSecClass as String
let SecAttrService: String = kSecAttrService as String
let SecAttrAccount: String = kSecAttrAccount as String
let SecValueData: String = kSecValueData as String
let SecReturnData: String = kSecReturnData as String
let SecMatchLimit: String = kSecMatchLimit as String

check(SecClass == "class", "a CF string reads back as String")
let object: AnyObject = kSecClassGenericPassword
check(object is NSString, "a CF string is a string object")

/// SwiftKeychainWrapper's wipe: each item class passed as `AnyObject`.
@discardableResult
func deleteKeychainSecClass(_ secClass: AnyObject) -> Bool {
    let query = [SecClass: secClass]
    let status: OSStatus = SecItemDelete(query as CFDictionary)
    return status == errSecSuccess || status == errSecItemNotFound
}

// Added through a dictionary whose keys are optional, as SwiftKeychainWrapper builds one.
let secret = Data("secret".utf8)
var item: [String?: AnyObject] = [SecClass: kSecClassGenericPassword]
item[SecAttrService] = "wrapper" as AnyObject
item[SecAttrAccount] = "me" as AnyObject
item[SecValueData] = secret as AnyObject
check(SecItemAdd(item as CFDictionary, nil) == errSecSuccess, "an item adds from a dictionary of optional keys")

var found: AnyObject?
let query: [String: Any] = [SecClass: kSecClassGenericPassword, SecAttrService: "wrapper", SecAttrAccount: "me",
                            SecReturnData: kCFBooleanTrue!, SecMatchLimit: kSecMatchLimitOne]
check(SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, "the item is found by its string-object class")
check((found as? Data) == secret, "its data comes back")
var attributes: AnyObject?
var attributeQuery = query
attributeQuery[kSecReturnAttributes as String] = kCFBooleanTrue!
attributeQuery[kSecReturnData as String] = nil
check(SecItemCopyMatching(attributeQuery as CFDictionary, &attributes) == errSecSuccess, "the item's attributes are found")
let group = (attributes as? [AnyHashable: Any])?[kSecAttrAccessGroup as String] as? String
check(group?.split(separator: ".").count ?? 0 >= 2, "an item named no access group joins the app's, team prefix first (MakeItSo)")

check(deleteKeychainSecClass(kSecClassGenericPassword), "the generic passwords wipe")
check(deleteKeychainSecClass(kSecClassInternetPassword), "the internet passwords wipe")
check(deleteKeychainSecClass(kSecClassCertificate), "the certificates wipe")
check(deleteKeychainSecClass(kSecClassKey), "the keys wipe")
check(deleteKeychainSecClass(kSecClassIdentity), "the identities wipe")
found = nil
check(SecItemCopyMatching(query as CFDictionary, &found) == errSecItemNotFound, "the wiped item is gone")
// A literal keyed by the constants themselves, as most keychain code writes it.
check(SecItemAdd([kSecClass: kSecClassGenericPassword, kSecAttrAccount: "literal" as CFString] as CFDictionary, nil) == errSecSuccess,
      "an item adds from a literal keyed by the constants")
check(SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrAccount: "literal" as CFString] as CFDictionary) == errSecSuccess,
      "the literal's item deletes")

// A CF string converts to a stream property key, as EhPanda's stream settings do.
let level = kCFStreamSocketSecurityLevelNegotiatedSSL as Stream.PropertyKey
check(level.rawValue == "kCFStreamSocketSecurityLevelNegotiatedSSL", "a CF string bridges to a stream property key")
// The stream property names are CF strings too, read as strings and as keys (EhPanda's
// DFExtensions: `Stream.PropertyKey(kCFStreamPropertySSLPeerTrust as String)`,
// `let key = kCFStreamPropertySSLSettings as String`, `key as Stream.PropertyKey` on a CF string).
let trustKey = Stream.PropertyKey(kCFStreamPropertySSLPeerTrust as String)
check(trustKey.rawValue == "kCFStreamPropertySSLPeerTrust", "a stream property name reads as a string")
let settingsName: CFString = kCFStreamPropertySSLSettings
check((settingsName as Stream.PropertyKey).rawValue == kCFStreamPropertySSLSettings as String,
      "a stream property name converts to a key")
let pairHost = CFStreamPropertyKey(kCFStreamPropertySocketRemoteHostName)
check(pairHost.rawValue as String == "kCFStreamPropertySocketRemoteHostName", "a CF stream key takes a property name")

// Tags and errors read CF strings.
let png = UTTypeCreatePreferredIdentifierForTag(kUTTagClassFilenameExtension, "PNG" as CFString, nil)?.takeRetainedValue()
check(png.map { $0 as String } == "public.png", "a filename extension names its type")
let info: [String: Any] = ["reason": "test"]
let error = CFErrorCreate(nil, "example.domain" as CFString, 7, info as CFDictionary)
check(error?.domain == "example.domain" && error?.code == 7, "an error takes a CF string domain")
check((CFErrorCopyUserInfo(error) as? [String: Any])?["reason"] as? String == "test", "its user info comes back as a dictionary")

// A file's size is an NSNumber, as Foundation's: SwiftyBeaver forces it to UInt64 (EhPanda).
let sizedFile = FileManager.default.temporaryDirectory.appendingPathComponent("sized.txt")
try? Data("12345".utf8).write(to: sizedFile)
let sizeAttributes = (try? FileManager.default.attributesOfItem(atPath: sizedFile.path)) ?? [:]
check(sizeAttributes[.size] as? UInt64 == 5, "a file's size reads as UInt64")
check(sizeAttributes[.size] as? Int == 5 && (sizeAttributes[.size] as? NSNumber)?.intValue == 5, "and as Int and NSNumber")

if failures > 0 {
    print("\(failures) check(s) failed")
    fatalError("CF types as classes")
}
print("All checks passed")
