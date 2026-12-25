#import <Foundation/Foundation.h>

@interface DeviceSpecificEncryptionParameters : NSObject

@property (nonatomic, strong) NSData * _Nonnull key;
@property (nonatomic, strong) NSData * _Nonnull salt;

@end

@interface BuildConfig : NSObject

- (instancetype _Nonnull)initWithBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId;

@property (nonatomic, readonly) int32_t apiId;
@property (nonatomic, strong, readonly) NSString * _Nonnull apiHash;
@property (nonatomic, readonly) bool isInternalBuild;
@property (nonatomic, readonly) bool isAppStoreBuild;
@property (nonatomic, readonly) int64_t appStoreId;
@property (nonatomic, strong, readonly) NSString * _Nonnull appSpecificUrlScheme;
@property (nonatomic, readonly) bool isICloudEnabled;
@property (nonatomic, readonly) bool isSiriEnabled;

+ (NSString * _Nullable)keychainAccessGroupForBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId NS_SWIFT_NAME(keychainAccessGroup(baseAppBundleId:));

+ (int32_t)builtInApiId;
+ (NSString * _Nonnull)builtInApiHash;
+ (BOOL)hasCustomApiCredentialsForBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId;
+ (int32_t)effectiveApiIdForSharedContainerPath:(NSString * _Nonnull)sharedContainerPath fallback:(int32_t)fallback NS_SWIFT_NAME(effectiveApiId(forSharedContainerPath:fallback:));
+ (BOOL)setCustomApiId:(int32_t)apiId apiHash:(NSString * _Nonnull)apiHash baseAppBundleId:(NSString * _Nonnull)baseAppBundleId sharedContainerPath:(NSString * _Nullable)sharedContainerPath error:(NSError * _Nullable * _Nullable)error NS_SWIFT_NAME(setCustomApiId(_:apiHash:baseAppBundleId:sharedContainerPath:));
+ (BOOL)syncRuntimeApiIdForBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId sharedContainerPath:(NSString * _Nonnull)sharedContainerPath NS_SWIFT_NAME(syncRuntimeApiId(baseAppBundleId:sharedContainerPath:));
+ (BOOL)clearCustomApiCredentialsForBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId sharedContainerPath:(NSString * _Nullable)sharedContainerPath NS_SWIFT_NAME(clearCustomApiCredentials(baseAppBundleId:sharedContainerPath:));

+ (DeviceSpecificEncryptionParameters * _Nonnull)deviceSpecificEncryptionParameters:(NSString * _Nonnull)rootPath baseAppBundleId:(NSString * _Nonnull)baseAppBundleId;
- (NSData * _Nullable)bundleDataWithAppToken:(NSData * _Nullable)appToken tokenType:(NSString * _Nullable)tokenType tokenEnvironment:(NSString * _Nullable)tokenEnvironment signatureDict:(NSDictionary * _Nullable)signatureDict;

+ (void)getHardwareEncryptionAvailableWithBaseAppBundleId:(NSString * _Nonnull)baseAppBundleId completion:(void (^ _Nonnull)(NSData * _Nullable))completion;
+ (void)encryptApplicationSecret:(NSData * _Nonnull)secret baseAppBundleId:(NSString * _Nonnull)baseAppBundleId completion:(void (^ _Nonnull)(NSData * _Nullable, NSData * _Nullable))completion;
+ (void)decryptApplicationSecret:(NSData * _Nonnull)secret publicKey:(NSData * _Nonnull)publicKey baseAppBundleId:(NSString * _Nonnull)baseAppBundleId completion:(void (^ _Nonnull)(NSData * _Nullable, bool))completion;

@end
