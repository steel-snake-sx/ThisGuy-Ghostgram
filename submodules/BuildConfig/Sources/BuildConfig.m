#import <BuildConfig/BuildConfig.h>

#include <errno.h>
#include <fcntl.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>

static NSString *const kThisGuyPrivateApiFileName = @".thisguy-telegram-api-v1.json";
static NSString *const kThisGuySharedApiIdFileName = @".thisguy-api-id-v1.json";

static BOOL thisGuyIsValidApiId(int64_t value) {
    return value >= 1 && value <= INT32_MAX;
}

static NSString * _Nullable thisGuyNormalizedApiHash(NSString * _Nullable value) {
    if (![value isKindOfClass:[NSString class]]) {
        return nil;
    }
    NSString *trimmed = [[value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    if (trimmed.length != 32 || [trimmed isEqualToString:[@"" stringByPaddingToLength:32 withString:@"0" startingAtIndex:0]]) {
        return nil;
    }
    for (NSUInteger i = 0; i < 32; i++) {
        unichar c = [trimmed characterAtIndex:i];
        BOOL hex = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f');
        if (!hex) {
            return nil;
        }
    }
    return trimmed;
}

static NSData * _Nullable thisGuyReadRegularFileNoFollow(NSString * _Nonnull path, size_t maxBytes) {
    int fd = open([path fileSystemRepresentation], O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK);
    if (fd < 0) {
        return nil;
    }
    struct stat info;
    if (fstat(fd, &info) != 0 || !S_ISREG(info.st_mode) || info.st_nlink != 1 || info.st_size <= 0 || (size_t)info.st_size > maxBytes) {
        close(fd);
        return nil;
    }
    NSMutableData *data = [NSMutableData dataWithLength:(NSUInteger)info.st_size];
    size_t offset = 0;
    uint8_t *bytes = (uint8_t *)data.mutableBytes;
    while (offset < (size_t)info.st_size) {
        ssize_t count = read(fd, bytes + offset, (size_t)info.st_size - offset);
        if (count <= 0) {
            close(fd);
            return nil;
        }
        offset += (size_t)count;
    }
    close(fd);
    return data;
}

static NSString * _Nullable thisGuyPrivateApiFilePath(void) {
    NSArray<NSURL *> *urls = [[NSFileManager defaultManager] URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask];
    NSURL *dir = urls.firstObject;
    if (dir == nil) {
        return nil;
    }
    return [[dir URLByAppendingPathComponent:kThisGuyPrivateApiFileName] path];
}

static NSDictionary * _Nullable thisGuyLoadPrivateApiCredentials(NSString * _Nonnull baseAppBundleId) {
    NSString *currentBundleId = [[NSBundle mainBundle] bundleIdentifier];
    if (currentBundleId == nil || ![currentBundleId isEqualToString:baseAppBundleId]) {
        return nil;
    }
    NSString *path = thisGuyPrivateApiFilePath();
    if (path == nil) {
        return nil;
    }
    NSData *data = thisGuyReadRegularFileNoFollow(path, 1024);
    if (data == nil) {
        return nil;
    }
    id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![parsed isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    NSDictionary *dict = (NSDictionary *)parsed;
    NSNumber *version = dict[@"version"];
    NSNumber *apiIdNumber = dict[@"apiId"];
    NSString *apiHash = thisGuyNormalizedApiHash(dict[@"apiHash"]);
    if (![version isKindOfClass:[NSNumber class]] || version.intValue != 1 || ![apiIdNumber isKindOfClass:[NSNumber class]] || !thisGuyIsValidApiId(apiIdNumber.longLongValue) || apiHash == nil) {
        return nil;
    }
    return @{
        @"apiId": @((int32_t)apiIdNumber.intValue),
        @"apiHash": apiHash
    };
}

static NSNumber * _Nullable thisGuyLoadSharedApiId(NSString * _Nonnull containerPath) {
    if (containerPath.length == 0) {
        return nil;
    }
    NSString *path = [containerPath stringByAppendingPathComponent:kThisGuySharedApiIdFileName];
    NSData *data = thisGuyReadRegularFileNoFollow(path, 256);
    if (data == nil) {
        return nil;
    }
    id parsed = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![parsed isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    NSDictionary *dict = (NSDictionary *)parsed;
    NSNumber *version = dict[@"version"];
    NSNumber *apiIdNumber = dict[@"apiId"];
    if (![version isKindOfClass:[NSNumber class]] || version.intValue != 1 || ![apiIdNumber isKindOfClass:[NSNumber class]] || !thisGuyIsValidApiId(apiIdNumber.longLongValue)) {
        return nil;
    }
    return @((int32_t)apiIdNumber.intValue);
}

static void thisGuyWriteProtectedJson(NSData * _Nonnull data, NSString * _Nonnull path, BOOL isPrivate, NSError * _Nullable * _Nullable error) {
    NSString *parent = [path stringByDeletingLastPathComponent];
    [[NSFileManager defaultManager] createDirectoryAtPath:parent withIntermediateDirectories:YES attributes:nil error:nil];
    NSDataWritingOptions options = NSDataWritingAtomic;
#if TARGET_OS_IPHONE
    options |= isPrivate ? NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication : NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication;
#endif
    BOOL ok = [data writeToFile:path options:options error:error];
    if (ok) {
        chmod([path fileSystemRepresentation], isPrivate ? 0600 : 0640);
        NSURL *url = [NSURL fileURLWithPath:path];
        [url setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
    }
}

static void thisGuySyncSharedApiId(NSNumber * _Nullable apiIdNumber, NSString * _Nonnull baseAppBundleId, NSString * _Nullable sharedContainerPath) {
    NSMutableSet<NSString *> *targets = [NSMutableSet set];
    if (sharedContainerPath.length > 0) {
        [targets addObject:sharedContainerPath];
    }
    NSURL *standardGroup = [[NSFileManager defaultManager] containerURLForSecurityApplicationGroupIdentifier:[@"group." stringByAppendingString:baseAppBundleId]];
    if (standardGroup.path.length > 0) {
        [targets addObject:standardGroup.path];
    }
    for (NSString *dir in targets) {
        NSString *path = [dir stringByAppendingPathComponent:kThisGuySharedApiIdFileName];
        if (apiIdNumber == nil) {
            [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
        } else {
            NSDictionary *payload = @{ @"version": @1, @"apiId": apiIdNumber };
            NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
            if (data != nil) {
                thisGuyWriteProtectedJson(data, path, NO, nil);
            }
        }
    }
}

static NSString *telegramApplicationSecretKey = @"telegramApplicationSecretKey_v3";
API_AVAILABLE(ios(10))
@interface LocalPrivateKey : NSObject {
    SecKeyRef _privateKey;
    SecKeyRef _publicKey;
}

- (NSData * _Nullable)encrypt:(NSData * _Nonnull)data;
- (NSData * _Nullable)decrypt:(NSData * _Nonnull)data cancelled:(bool *)cancelled;

@end

@implementation LocalPrivateKey

- (instancetype _Nonnull)initWithPrivateKey:(SecKeyRef)privateKey publicKey:(SecKeyRef)publicKey {
    self = [super init];
    if (self != nil) {
        _privateKey = (SecKeyRef)CFRetain(privateKey);
        _publicKey = (SecKeyRef)CFRetain(publicKey);
    }
    return self;
}

- (void)dealloc {
    CFRelease(_privateKey);
    CFRelease(_publicKey);
}

- (NSData * _Nullable)getPublicKey {
    NSData *result = CFBridgingRelease(SecKeyCopyExternalRepresentation(_publicKey, nil));
    return result;
}

- (NSData * _Nullable)encrypt:(NSData * _Nonnull)data {
    if (data.length % 16 != 0) {
        return nil;
    }
    
    CFErrorRef error = NULL;
    NSData *cipherText = (NSData *)CFBridgingRelease(SecKeyCreateEncryptedData(_publicKey, kSecKeyAlgorithmECIESEncryptionCofactorX963SHA256AESGCM, (__bridge CFDataRef)data, &error));
    
    if (!cipherText) {
        __unused NSError *err = CFBridgingRelease(error);
        return nil;
    }
    
    return cipherText;
}

- (NSData * _Nullable)decrypt:(NSData * _Nonnull)data cancelled:(bool *)cancelled {    
    CFErrorRef error = NULL;
    NSData *plainText = (NSData *)CFBridgingRelease(SecKeyCreateDecryptedData(_privateKey, kSecKeyAlgorithmECIESEncryptionCofactorX963SHA256AESGCM, (__bridge CFDataRef)data, &error));
    
    if (!plainText) {
        __unused NSError *err = CFBridgingRelease(error);
        if (err.code == -2) {
            if (cancelled) {
                *cancelled = true;
            }
        }
        return nil;
    }
    
    return plainText;
}

@end

@interface BuildConfig () {
    NSData * _Nullable _bundleData;
    int32_t _apiId;
    NSString * _Nonnull _apiHash;
    NSMutableDictionary * _Nonnull _dataDict;
}

@end

@implementation DeviceSpecificEncryptionParameters

- (instancetype)initWithKey:(NSData * _Nonnull)key salt:(NSData * _Nonnull)salt {
    self = [super init];
    if (self != nil) {
        _key = key;
        _salt = salt;
    }
    return self;
}

@end

@implementation BuildConfig

+ (NSString *)bundleId {
    NSDictionary *query = [NSDictionary dictionaryWithObjectsAndKeys:
        (__bridge NSString *)kSecClassGenericPassword, (__bridge NSString *)kSecClass,
        @"bundleSeedID", kSecAttrAccount,
        @"", kSecAttrService,
        (id)kCFBooleanTrue, kSecReturnAttributes,
    nil];
    CFDictionaryRef result = nil;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, (CFTypeRef *)&result);
    if (status == errSecItemNotFound) {
        status = SecItemAdd((__bridge CFDictionaryRef)query, (CFTypeRef *)&result);
    }
    if (status != errSecSuccess) {
        return nil;
    }
    NSString *accessGroup = [(__bridge NSDictionary *)result objectForKey:(__bridge NSString *)kSecAttrAccessGroup];
    NSArray *components = [accessGroup componentsSeparatedByString:@"."];
    NSString *bundleSeedID = [[components objectEnumerator] nextObject];
    CFRelease(result);
    return bundleSeedID;
}

+ (instancetype _Nonnull)sharedBuildConfig {
    static BuildConfig *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[BuildConfig alloc] init];
    });
    return instance;
}

- (instancetype _Nonnull)initWithBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId {
    self = [super init];
    if (self != nil) {
        _apiId = 0; // No bundled Telegram credentials in any target.
        _apiHash = @"";

        NSDictionary *custom = thisGuyLoadPrivateApiCredentials(baseAppBundleId);
        if (custom != nil) {
            _apiId = [custom[@"apiId"] intValue];
            _apiHash = custom[@"apiHash"];
        } else {
            NSString *currentBundleId = [[NSBundle mainBundle] bundleIdentifier];
            if (currentBundleId == nil || ![currentBundleId isEqualToString:baseAppBundleId]) {
                NSURL *groupUrl = [[NSFileManager defaultManager] containerURLForSecurityApplicationGroupIdentifier:[@"group." stringByAppendingString:baseAppBundleId]];
                if (groupUrl.path.length > 0) {
                    NSNumber *overrideId = thisGuyLoadSharedApiId(groupUrl.path);
                    if (overrideId != nil) {
                        _apiId = overrideId.intValue;
                    }
                }
            }
        }

        _dataDict = [[NSMutableDictionary alloc] init];
        
        if (baseAppBundleId != nil) {
            _dataDict[@"bundleId"] = baseAppBundleId;
        }
    }
    return self;
}

+ (int32_t)builtInApiId {
    return 0;
}

+ (NSString * _Nonnull)builtInApiHash {
    return @"";
}

+ (BOOL)hasCustomApiCredentialsForBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId {
    return thisGuyLoadPrivateApiCredentials(baseAppBundleId) != nil;
}

+ (int32_t)effectiveApiIdForSharedContainerPath:(NSString * _Nonnull)sharedContainerPath fallback:(int32_t)fallback {
    NSNumber *overrideId = thisGuyLoadSharedApiId(sharedContainerPath);
    if (overrideId != nil) {
        return overrideId.intValue;
    }
    return fallback;
}

+ (BOOL)setCustomApiId:(int32_t)apiId apiHash:(NSString * _Nonnull)apiHash baseAppBundleId:(NSString * _Nonnull)baseAppBundleId sharedContainerPath:(NSString * _Nullable)sharedContainerPath error:(NSError * _Nullable * _Nullable)error {
    NSString *normalizedHash = thisGuyNormalizedApiHash(apiHash);
    if (!thisGuyIsValidApiId(apiId) || normalizedHash == nil) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:@"ThisGuy.BuildConfig" code:1 userInfo:@{ NSLocalizedDescriptionKey: @"Invalid API ID or API Hash" }];
        }
        return NO;
    }
    NSString *currentBundleId = [[NSBundle mainBundle] bundleIdentifier];
    if (currentBundleId == nil || ![currentBundleId isEqualToString:baseAppBundleId]) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:@"ThisGuy.BuildConfig" code:2 userInfo:@{ NSLocalizedDescriptionKey: @"Custom API credentials can only be updated from the main app" }];
        }
        return NO;
    }
    NSString *path = thisGuyPrivateApiFilePath();
    if (path == nil) {
        return NO;
    }
    NSDictionary *payload = @{
        @"version": @1,
        @"apiId": @(apiId),
        @"apiHash": normalizedHash
    };
    NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:error];
    if (data == nil) {
        return NO;
    }
    NSError *writeError = nil;
    thisGuyWriteProtectedJson(data, path, YES, &writeError);
    if (writeError != nil) {
        if (error != NULL) {
            *error = writeError;
        }
        return NO;
    }
    // Sync ONLY the non-secret numeric apiId for extensions; apiHash never leaves the main app sandbox.
    thisGuySyncSharedApiId(@(apiId), baseAppBundleId, sharedContainerPath);
    return YES;
}

// Refresh only the numeric identifier in the authorized active group; never rewrite
// the private hash on every launch and never export it into the group.
+ (BOOL)syncRuntimeApiIdForBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId sharedContainerPath:(NSString * _Nonnull)sharedContainerPath {
    NSDictionary *custom = thisGuyLoadPrivateApiCredentials(baseAppBundleId);
    NSNumber *apiId = custom[@"apiId"];
    if (apiId == nil || sharedContainerPath.length == 0) {
        return NO;
    }
    thisGuySyncSharedApiId(apiId, baseAppBundleId, sharedContainerPath);
    return [thisGuyLoadSharedApiId(sharedContainerPath) isEqualToNumber:apiId];
}

+ (BOOL)clearCustomApiCredentialsForBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId sharedContainerPath:(NSString * _Nullable)sharedContainerPath {
    NSString *path = thisGuyPrivateApiFilePath();
    if (path != nil) {
        [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
    }
    thisGuySyncSharedApiId(nil, baseAppBundleId, sharedContainerPath);
    return YES;
}

- (NSData * _Nullable)bundleDataWithAppToken:(NSData * _Nullable)appToken tokenType:(NSString * _Nullable)tokenType tokenEnvironment:(NSString * _Nullable)tokenEnvironment signatureDict:(NSDictionary * _Nullable)signatureDict {
    NSMutableDictionary *dataDict = [[NSMutableDictionary alloc] initWithDictionary:_dataDict];
    if (appToken != nil) {
        dataDict[@"device_token"] = [appToken base64EncodedStringWithOptions:0];
        if (tokenType != nil) {
            dataDict[@"device_token_type"] = tokenType;
        }
        if (tokenEnvironment != nil) {
            dataDict[@"device_token_environment"] = tokenEnvironment;
        }
    }
    float tzOffset = [[NSTimeZone systemTimeZone] secondsFromGMT];
    dataDict[@"tz_offset"] = @((int)tzOffset);
    if (signatureDict != nil) {
        for (id<NSCopying> key in signatureDict.allKeys) {
            dataDict[key] = signatureDict[key];
        }
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:dataDict options:0 error:nil];
    return data;
}

- (int32_t)apiId {
    return _apiId;
}

- (NSString * _Nonnull)apiHash {
    return _apiHash;
}

- (bool)isInternalBuild {
    return APP_CONFIG_IS_INTERNAL_BUILD;
}

- (bool)isAppStoreBuild {
    return APP_CONFIG_IS_APPSTORE_BUILD;
}

- (int64_t)appStoreId {
    return APP_CONFIG_APPSTORE_ID;
}

- (NSString *)appSpecificUrlScheme {
    return @(APP_SPECIFIC_URL_SCHEME);
}

- (bool)isICloudEnabled {
    return APP_CONFIG_IS_ICLOUD_ENABLED;
}

- (bool)isSiriEnabled {
    return APP_CONFIG_IS_SIRI_ENABLED;
}

+ (NSString * _Nullable)bundleSeedId {
    NSDictionary *query = [NSDictionary dictionaryWithObjectsAndKeys:
       (__bridge NSString *)kSecClassGenericPassword, (__bridge NSString *)kSecClass,
       @"bundleSeedID", kSecAttrAccount,
       @"", kSecAttrService,
       (id)kCFBooleanTrue, kSecReturnAttributes,
    nil];
    CFDictionaryRef result = nil;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, (CFTypeRef *)&result);
    if (status == errSecItemNotFound) {
        status = SecItemAdd((__bridge CFDictionaryRef)query, (CFTypeRef *)&result);
    }
    if (status != errSecSuccess) {
        return nil;
    }
    NSString *accessGroup = [(__bridge NSDictionary *)result objectForKey:(__bridge NSString *)kSecAttrAccessGroup];
    NSArray *components = [accessGroup componentsSeparatedByString:@"."];
    NSString *bundleSeedID = [[components objectEnumerator] nextObject];
    CFRelease(result);
    return bundleSeedID;
}

+ (NSString * _Nullable)keychainAccessGroupForBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId {
    NSString *bundleSeedId = [self bundleSeedId];
    if (bundleSeedId.length == 0 || baseAppBundleId.length == 0) {
        return nil;
    }
    return [bundleSeedId stringByAppendingFormat:@".%@", baseAppBundleId];
}

+ (NSData * _Nullable)applicationSecretTag:(bool)isCheckKey {
    if (isCheckKey) {
        return [[telegramApplicationSecretKey stringByAppendingString:@"_check"] dataUsingEncoding:NSUTF8StringEncoding];
    } else {
        return [telegramApplicationSecretKey dataUsingEncoding:NSUTF8StringEncoding];
    }
}

+ (LocalPrivateKey * _Nullable)getApplicationSecretKey:(NSString * _Nonnull)baseAppBundleId isCheckKey:(bool)isCheckKey API_AVAILABLE(ios(10)) {
    NSString *bundleSeedId = [self bundleSeedId];
    if (bundleSeedId == nil) {
        return nil;
    }
    
    NSData *applicationTag = [self applicationSecretTag:isCheckKey];
    NSString *accessGroup = [bundleSeedId stringByAppendingFormat:@".%@", baseAppBundleId];
    
    NSDictionary *query = @{
        (id)kSecClass: (id)kSecClassKey,
        (id)kSecAttrApplicationTag: applicationTag,
        (id)kSecAttrKeyType: (id)kSecAttrKeyTypeECSECPrimeRandom,
        (id)kSecAttrAccessGroup: (id)accessGroup,
        (id)kSecReturnRef: @YES
    };
    SecKeyRef privateKey = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, (CFTypeRef *)&privateKey);
    if (status != errSecSuccess) {
        return nil;
    }
    
    SecKeyRef publicKey = SecKeyCopyPublicKey(privateKey);
    if (!publicKey) {
        if (privateKey) {
            CFRelease(privateKey);
        }
        return nil;
    }
    
    LocalPrivateKey *result = [[LocalPrivateKey alloc] initWithPrivateKey:privateKey publicKey:publicKey];
    
    if (publicKey) {
        CFRelease(publicKey);
    }
    if (privateKey) {
        CFRelease(privateKey);
    }
    
    return result;
}

+ (bool)removeApplicationSecretKey:(NSString * _Nonnull)baseAppBundleId isCheckKey:(bool)isCheckKey API_AVAILABLE(ios(10)) {
    NSString *bundleSeedId = [self bundleSeedId];
    if (bundleSeedId == nil) {
        return nil;
    }
    
    NSData *applicationTag = [self applicationSecretTag:isCheckKey];
    NSString *accessGroup = [bundleSeedId stringByAppendingFormat:@".%@", baseAppBundleId];
    
    NSDictionary *query = @{
        (id)kSecClass: (id)kSecClassKey,
        (id)kSecAttrApplicationTag: applicationTag,
        (id)kSecAttrKeyType: (id)kSecAttrKeyTypeECSECPrimeRandom,
        (id)kSecAttrAccessGroup: (id)accessGroup
    };
    OSStatus status = SecItemDelete((__bridge CFDictionaryRef)query);
    if (status != errSecSuccess) {
        return false;
    }
    return true;
}

+ (LocalPrivateKey * _Nullable)addApplicationSecretKey:(NSString * _Nonnull)baseAppBundleId isCheckKey:(bool)isCheckKey API_AVAILABLE(ios(10)) {
    NSString *bundleSeedId = [self bundleSeedId];
    if (bundleSeedId == nil) {
        return nil;
    }
    
    NSData *applicationTag = [self applicationSecretTag:isCheckKey];
    NSString *accessGroup = [bundleSeedId stringByAppendingFormat:@".%@", baseAppBundleId];
    
    SecAccessControlRef access;
    if (isCheckKey) {
        access = SecAccessControlCreateWithFlags(kCFAllocatorDefault, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, kSecAccessControlPrivateKeyUsage, NULL);
    } else {
        access = SecAccessControlCreateWithFlags(kCFAllocatorDefault, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, kSecAccessControlUserPresence | kSecAccessControlPrivateKeyUsage, NULL);
    }
    NSDictionary *attributes = @{
        (id)kSecAttrKeyType: (id)kSecAttrKeyTypeECSECPrimeRandom,
        (id)kSecAttrKeySizeInBits: @256,
        (id)kSecAttrTokenID: (id)kSecAttrTokenIDSecureEnclave,
        (id)kSecPrivateKeyAttrs: @{
            (id)kSecAttrIsPermanent: @YES,
            (id)kSecAttrApplicationTag: applicationTag,
            (id)kSecAttrAccessControl: (__bridge id)access,
            (id)kSecAttrAccessGroup: (id)accessGroup,
        },
    };
    
    CFErrorRef error = NULL;
    SecKeyRef privateKey = SecKeyCreateRandomKey((__bridge CFDictionaryRef)attributes, &error);
    if (!privateKey) {
        if (access) {
            CFRelease(access);
        }
        
        __unused NSError *err = CFBridgingRelease(error);
        return nil;
    }
    
    SecKeyRef publicKey = SecKeyCopyPublicKey(privateKey);
    if (!publicKey) {
        if (privateKey) {
            CFRelease(privateKey);
        }
        if (access) {
            CFRelease(access);
        }
        
        __unused NSError *err = CFBridgingRelease(error);
        return nil;
    }
    
    LocalPrivateKey *result = [[LocalPrivateKey alloc] initWithPrivateKey:privateKey publicKey:publicKey];
    
    if (publicKey) {
        CFRelease(publicKey);
    }
    if (privateKey) {
        CFRelease(privateKey);
    }
    if (access) {
        CFRelease(access);
    }
    
    return result;
}

+ (DeviceSpecificEncryptionParameters * _Nonnull)deviceSpecificEncryptionParameters:(NSString * _Nonnull)rootPath baseAppBundleId:(NSString * _Nonnull)baseAppBundleId {
    CFAbsoluteTime startTime = CFAbsoluteTimeGetCurrent();
    
    NSString *filePath = [rootPath stringByAppendingPathComponent:@".tempkey"];
    //NSString *encryptedPath = [rootPath stringByAppendingPathComponent:@".tempkeyEncrypted"];
    
    // The app and its extensions (notification service, widget, intents) derive the key
    // independently. Two processes that both find no key (or both find a 32-byte key that
    // still needs a salt) would each generate different random material and the last
    // writer would win, leaving the other's freshly keyed database unreadable. Serialize
    // the read-generate-write sequence with an advisory lock held across the whole step.
    NSString *lockPath = [rootPath stringByAppendingPathComponent:@".tempkey.lock"];
    // Bounded: the holder may be suspended by iOS between taking and releasing the lock,
    // and a blocked waiter would stall the app's launch or burn an extension's budget. After
    // ~2 s proceed unlocked, which is what this code always did before the lock existed.
    int lockFd = open([lockPath fileSystemRepresentation], O_CREAT | O_RDWR | O_CLOEXEC, S_IRUSR | S_IWUSR);
    BOOL locked = NO;
    if (lockFd >= 0) {
        for (int attempt = 0; attempt < 100; attempt++) {
            if (flock(lockFd, LOCK_EX | LOCK_NB) == 0) {
                locked = YES;
                break;
            }
            if (errno != EWOULDBLOCK) {
                break;
            }
            usleep(20 * 1000);
        }
        if (!locked) {
            NSLog(@"deviceSpecificEncryptionParameters: proceeding without the key lock");
        }
    }
    
    NSData *currentData = [NSData dataWithContentsOfFile:filePath];
    NSData *resultData = nil;
    if (currentData != nil && currentData.length == 32 + 16) {
        resultData = currentData;
    }
    if (resultData == nil) {
        NSMutableData *randomData = [[NSMutableData alloc] initWithLength:32 + 16];
        if (SecRandomCopyBytes(kSecRandomDefault, randomData.length, randomData.mutableBytes) != errSecSuccess) {
            // This buffer becomes the database key and is persisted; it must never
            // be left at the all-zero contents initWithLength: gave it. arc4random_buf
            // cannot fail.
            arc4random_buf(randomData.mutableBytes, randomData.length);
        }
        if (currentData != nil && currentData.length == 32) { // upgrade key with salt
            [currentData getBytes:randomData.mutableBytes length:32];
        }
        resultData = randomData;
        // Atomic: a reader that does not take the lock (older builds) must never see a
        // torn write, which is indistinguishable from "no key yet".
        [resultData writeToFile:filePath atomically:true];
    }
    
    if (lockFd >= 0) {
        if (locked) {
            flock(lockFd, LOCK_UN);
        }
        close(lockFd);
    }
    
    /*if (@available(iOS 11, *)) {
        NSData *currentEncryptedData = [NSData dataWithContentsOfFile:encryptedPath];
        
        LocalPrivateKey *localPrivateKey = [self getLocalPrivateKey:baseAppBundleId];
        
        if (localPrivateKey == nil) {
            localPrivateKey = [self addLocalPrivateKey:baseAppBundleId];
        }
    
        if (localPrivateKey != nil) {
            if (currentEncryptedData != nil) {
                NSData *decryptedData = [localPrivateKey decrypt:currentEncryptedData];
                
                if (![resultData isEqualToData:decryptedData]) {
                    NSData *encryptedData = [localPrivateKey encrypt:resultData];
                    [encryptedData writeToFile:encryptedPath atomically:false];
                    //assert(false);
                }
            } else {
                NSData *encryptedData = [localPrivateKey encrypt:resultData];
                [encryptedData writeToFile:encryptedPath atomically:false];
            }
        }
    }*/
    
    CFAbsoluteTime endTime = CFAbsoluteTimeGetCurrent();
    NSLog(@"deviceSpecificEncryptionParameters took %f ms", (endTime - startTime) * 1000.0);
    
    NSData *key = [resultData subdataWithRange:NSMakeRange(0, 32)];
    NSData *salt = [resultData subdataWithRange:NSMakeRange(32, 16)];
    return [[DeviceSpecificEncryptionParameters alloc] initWithKey:key salt:salt];
}

+ (dispatch_queue_t)encryptionQueue {
    static dispatch_queue_t instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = dispatch_queue_create("encryptionQueue", 0);
    });
    return instance;
}

+ (void)getHardwareEncryptionAvailableWithBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId completion:(void (^)(NSData * _Nullable))completion {
    dispatch_async([self encryptionQueue], ^{
        LocalPrivateKey *checkKey = [self getApplicationSecretKey:baseAppBundleId isCheckKey:true];
        if (checkKey != nil) {
            NSData *sampleData = [checkKey encrypt:[NSData data]];
            if (sampleData == nil) {
                [self removeApplicationSecretKey:baseAppBundleId isCheckKey:false];
                [self removeApplicationSecretKey:baseAppBundleId isCheckKey:true];
            } else {
                NSData *decryptedData = [checkKey decrypt:sampleData cancelled: nil];
                if (decryptedData == nil) {
                    [self removeApplicationSecretKey:baseAppBundleId isCheckKey:false];
                    [self removeApplicationSecretKey:baseAppBundleId isCheckKey:true];
                }
            }
        } else {
            [self removeApplicationSecretKey:baseAppBundleId isCheckKey:false];
            [self removeApplicationSecretKey:baseAppBundleId isCheckKey:true];
        }
        
        LocalPrivateKey *privateKey = [self getApplicationSecretKey:baseAppBundleId isCheckKey:false];
        if (privateKey == nil) {
            [self removeApplicationSecretKey:baseAppBundleId isCheckKey:false];
            [self removeApplicationSecretKey:baseAppBundleId isCheckKey:true];
            privateKey = [self addApplicationSecretKey:baseAppBundleId isCheckKey:false];
            privateKey = [self addApplicationSecretKey:baseAppBundleId isCheckKey:true];
        }
        completion([privateKey getPublicKey]);
    });
}

+ (void)encryptApplicationSecret:(NSData * _Nonnull)secret baseAppBundleId:(NSString * _Nonnull)baseAppBundleId completion:(void (^)(NSData * _Nullable, NSData * _Nullable))completion {
    dispatch_async([self encryptionQueue], ^{
        LocalPrivateKey *privateKey = [self getApplicationSecretKey:baseAppBundleId isCheckKey:false];
        if (privateKey == nil) {
            [self removeApplicationSecretKey:baseAppBundleId isCheckKey:false];
            [self removeApplicationSecretKey:baseAppBundleId isCheckKey:true];
            privateKey = [self addApplicationSecretKey:baseAppBundleId isCheckKey:false];
            privateKey = [self addApplicationSecretKey:baseAppBundleId isCheckKey:true];
        }
        if (privateKey == nil) {
            completion(nil, nil);
            return;
        }
        NSData *result = [privateKey encrypt:secret];
        completion(result, [privateKey getPublicKey]);
    });
}

+ (void)decryptApplicationSecret:(NSData * _Nonnull)secret publicKey:(NSData * _Nonnull)publicKey baseAppBundleId:(NSString * _Nonnull)baseAppBundleId completion:(void (^)(NSData * _Nullable, bool))completion {
    dispatch_async([self encryptionQueue], ^{
        LocalPrivateKey *privateKey = [self getApplicationSecretKey:baseAppBundleId isCheckKey:false];
        if (privateKey == nil) {
            completion(nil, false);
            return;
        }
        if (privateKey == nil) {
            completion(nil, false);
            return;
        }
        NSData *currentPublicKey = [privateKey getPublicKey];
        if (currentPublicKey == nil) {
            completion(nil, false);
            return;
        }
        if (![publicKey isEqualToData:currentPublicKey]) {
            completion(nil, false);
            return;
        }
        bool cancelled = false;
        NSData *result = [privateKey decrypt:secret cancelled:&cancelled];
        completion(result, cancelled);
    });
}

@end
