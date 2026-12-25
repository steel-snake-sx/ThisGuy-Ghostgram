import UIKit
import PasscodeCore
import TelegramUI
import BuildConfig
import ShareExtensionContext
import SwiftSignalKit
import TelegramCore

@objc(ShareRootController)
class ShareRootController: UIViewController {
    private var impl: ShareRootControllerImpl?
    private var didShowStartupFailure = false
    private var setupMessage: String?
    
    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        
        self.modalPresentationStyle = .fullScreen
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func loadView() {
        super.loadView()
        
        if self.impl == nil {
            guard let appBundleIdentifier = Bundle.main.bundleIdentifier,
                  let lastDotRange = appBundleIdentifier.range(of: ".", options: [.backwards]) else {
                return
            }
            
            let baseAppBundleId = String(appBundleIdentifier[..<lastDotRange.lowerBound])
            
            let buildConfig = BuildConfig(baseAppBundleId: baseAppBundleId)
            
            let languagesCategory = "ios"
            
            let appGroupName = "group.\(baseAppBundleId)"
            guard let appGroupUrl = ThisGuyShareStore.extensionRoot(baseId: baseAppBundleId) else {
                self.setupMessage = "После обновления сначала открой Ghostgram, затем повтори отправку. Файл не отправлен."
                return
            }
            do {
                try PasscodeEnvironment.shared.configure(PasscodeConfiguration(appGroupIdentifier: appGroupName, processRole: .appExtension))
            } catch {
                return
            }
            
            let effectiveApiId = BuildConfig.effectiveApiId(forSharedContainerPath: appGroupUrl.path, fallback: 0)
            guard effectiveApiId > 0 else {
                self.setupMessage = "Open Ghostgram and configure Telegram API before sharing. Nothing has been sent."
                return
            }
            let rootPath = appGroupUrl.path + "/telegram-data"
            
            // Only the app creates a database. Never regenerate a key on a
            // locked device or while a storage change is in progress.
            let keyData: Data
            let protectedShare: Bool
            do {
                switch try ThisGuyShareVault.openShare(target: appGroupUrl) {
                case let .challenge(code):
                    self.setupMessage = "Код сопряжения\n\n\(code)\n\nСверь все четыре блока в Ghostgram → Настройки Ghostgram → Поделиться из других приложений. Этот файл не отправлен."
                    return
                case let .unlocked(data, secure):
                    keyData = data
                    protectedShare = secure
                }
            } catch {
                self.setupMessage = "Не удалось открыть хранилище. Если после обновления связь потеряна, открой Настройки Ghostgram → Поделиться из других приложений → Восстановить связь с расширением и сверь новый код. Файл не отправлен."
                return
            }
            let encryptionParameters: (Data, Data) = (keyData.subdata(in: 0 ..< 32), keyData.subdata(in: 32 ..< 48))
            
            let appVersion = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "unknown"
            
            var initialization = ShareRootControllerInitializationData(appBundleId: baseAppBundleId, appBuildType: buildConfig.isAppStoreBuild ? .public : .internal, appGroupPath: appGroupUrl.path, apiId: effectiveApiId, apiHash: buildConfig.apiHash, languagesCategory: languagesCategory, encryptionParameters: encryptionParameters, appVersion: appVersion, bundleData: buildConfig.bundleData(withAppToken: nil, tokenType: nil, tokenEnvironment: nil, signatureDict: nil), useBetaFeatures: !buildConfig.isAppStoreBuild, makeTempContext: { accountManager, appLockContext, applicationBindings, InitialPresentationDataAndSettings, networkArguments in
                return makeTempContext(
                    sharedContainerPath: appGroupUrl.path,
                    rootPath: rootPath,
                    appGroupPath: appGroupUrl.path,
                    accountManager: accountManager,
                    appLockContext: appLockContext,
                    encryptionParameters: EngineValueBoxEncryptionParameters(
                        forceEncryptionIfNoSet: protectedShare,
                        key: EngineValueBoxEncryptionParameters.Key(data: encryptionParameters.0)!,
                        salt: EngineValueBoxEncryptionParameters.Salt(data: encryptionParameters.1)!,
                        protectedShare: protectedShare
                    ),
                    applicationBindings: applicationBindings,
                    initialPresentationDataAndSettings: InitialPresentationDataAndSettings,
                    networkArguments: networkArguments,
                    buildConfig: buildConfig
                )
            })
            initialization.protectedShare = protectedShare
            self.impl = ShareRootControllerImpl(initializationData: initialization, getExtensionContext: { [weak self] in
                return self?.extensionContext
            })
            
            self.impl?.openUrl = { [weak self] url in
                guard let self, let url = URL(string: url) else {
                    return
                }
                let _ = self.openURL(url)
            }
        }
        
        self.impl?.loadView()
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        self.impl?.viewWillAppear()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard self.impl == nil, !self.didShowStartupFailure, let context = self.extensionContext else { return }
        self.didShowStartupFailure = true
        let alert = UIAlertController(title: "Ghostgram", message: self.setupMessage ?? "Открой Ghostgram → Ещё → Настройки Ghostgram → Поделиться из других приложений.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default, handler: { _ in
            context.cancelRequest(withError: NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError))
        }))
        self.present(alert, animated: true)
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        self.impl?.viewWillDisappear()
    }
    
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        self.impl?.viewWillDisappear()
    }
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        self.impl?.viewDidLayoutSubviews(view: self.view, traitCollection: self.traitCollection)
    }
    
    @objc func openURL(_ url: URL) -> Bool {
        var responder: UIResponder? = self
        while responder != nil {
            if let application = responder as? UIApplication {
                if #available(iOS 18.0, *) {
                    application.open(url, options: [:], completionHandler: nil)
                    return true
                } else {
                    return application.perform(#selector(openURL(_:)), with: url) != nil
                }
            }
            responder = responder?.next
        }
        return false
    }
}
