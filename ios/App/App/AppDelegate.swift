import UIKit
import Capacitor
import LocalAuthentication
import WebKit

// TRONCO DICOM para iPhone y iPad.
// El visor es el mismo tronco-dicom.html del programa de escritorio; esta parte nativa agrega lo que
// una página web no puede hacer en el iPhone: abrir estudios desde «Compartir» o la app Archivos,
// imprimir, bloquear la app con Face ID / Touch ID / código y abrir WhatsApp, correo o Safari.

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        return true
    }

    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: "Default Configuration",
                                          sessionRole: connectingSceneSession.role)
        config.delegateClass = SceneDelegate.self
        return config
    }
}

// MARK: - Vista principal: registra el plugin propio de TRONCO

class TroncoViewController: CAPBridgeViewController {
    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(TroncoNativePlugin())
    }
}

// MARK: - Estudios abiertos desde otras apps (Archivos, WhatsApp, Mail, AirDrop…)

final class OpenedFiles {
    static let shared = OpenedFiles()
    private(set) var pending: [[String: String]] = []
    weak var plugin: TroncoNativePlugin?

    /// Copia el archivo recibido a la carpeta temporal de la app y avisa al visor.
    func receive(_ url: URL) {
        guard url.isFileURL else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("recibidos/" + UUID().uuidString, isDirectory: true)
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let dest = dir.appendingPathComponent(url.lastPathComponent)
            try fm.copyItem(at: url, to: dest)
            // Lo que iOS deja en Documents/Inbox ya no hace falta
            if url.path.contains("/Documents/Inbox/") { try? fm.removeItem(at: url) }
            let item = ["url": dest.absoluteString, "name": url.lastPathComponent]
            if let p = plugin, p.ready {
                p.notifyListeners("fileOpened", data: item, retainUntilConsumed: false)
            } else {
                pending.append(item)
            }
        } catch {
            NSLog("TRONCO: no se pudo recibir %@: %@", url.path, error.localizedDescription)
        }
    }

    func takePending() -> [[String: String]] {
        let p = pending
        pending = []
        return p
    }
}

// MARK: - Bloqueo con Face ID / Touch ID / código del equipo

final class AppLock {
    static let shared = AppLock()
    private var cover: UIView?
    private var authenticating = false
    private var autoPrompted = false
    weak var window: UIWindow?

    private var flagURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("bloqueo-activado")
    }

    var enabled: Bool {
        get { (try? Data(contentsOf: flagURL)) != nil }
        set {
            if newValue { try? Data("1".utf8).write(to: flagURL, options: [.atomic, .completeFileProtection]) }
            else { try? FileManager.default.removeItem(at: flagURL) }
        }
    }

    static func biometryName() -> String {
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else { return "none" }
        switch ctx.biometryType {
        case .faceID: return "faceID"
        case .touchID: return "touchID"
        default: return "passcode"
        }
    }

    /// Tapa la pantalla (también oculta los datos del paciente en el selector de apps).
    func showCover() {
        autoPrompted = false
        guard enabled, cover == nil, let w = window else { return }
        let v = UIView(frame: w.bounds)
        v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        v.backgroundColor = UIColor(red: 13/255, green: 17/255, blue: 23/255, alpha: 1)
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 18
        stack.translatesAutoresizingMaskIntoConstraints = false
        if let icon = UIImage(named: "LogoTronco") {
            let iv = UIImageView(image: icon)
            iv.contentMode = .scaleAspectFit
            iv.translatesAutoresizingMaskIntoConstraints = false
            iv.widthAnchor.constraint(equalToConstant: 120).isActive = true
            iv.heightAnchor.constraint(equalToConstant: 120).isActive = true
            stack.addArrangedSubview(iv)
        }
        let label = UILabel()
        label.text = "TRONCO DICOM está bloqueado"
        label.textColor = UIColor(white: 0.9, alpha: 1)
        label.font = .systemFont(ofSize: 18, weight: .semibold)
        stack.addArrangedSubview(label)
        let button = UIButton(type: .system)
        button.setTitle("Desbloquear", for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 18, weight: .semibold)
        button.addTarget(self, action: #selector(unlockTapped), for: .touchUpInside)
        stack.addArrangedSubview(button)
        v.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: v.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: v.centerYAnchor)
        ])
        w.addSubview(v)
        cover = v
    }

    @objc private func unlockTapped() { unlock() }

    /// Al volver a la app se pide una sola vez; si se cancela queda el botón «Desbloquear».
    func autoUnlock() {
        guard !autoPrompted else { return }
        autoPrompted = true
        unlock()
    }

    func unlock() {
        guard cover != nil, !authenticating else { return }
        let ctx = LAContext()
        var err: NSError?
        // Sin código configurado en el equipo no hay forma de bloquear: se abre directamente.
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else { removeCover(); return }
        authenticating = true
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Desbloquear TRONCO DICOM") { ok, _ in
            DispatchQueue.main.async {
                self.authenticating = false
                if ok { self.removeCover() }
            }
        }
    }

    private func removeCover() {
        cover?.removeFromSuperview()
        cover = nil
    }
}

// MARK: - Plugin que usa el visor (window.Capacitor.Plugins.TroncoNative)

@objc(TroncoNativePlugin)
public class TroncoNativePlugin: CAPPlugin, CAPBridgedPlugin, WKNavigationDelegate {
    public let identifier = "TroncoNativePlugin"
    public let jsName = "TroncoNative"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "ready", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "print", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "printHtml", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "openExternal", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "getLock", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setLock", returnType: CAPPluginReturnPromise)
    ]

    var ready = false
    private var printWebView: WKWebView?
    private var printCall: CAPPluginCall?

    override public func load() {
        OpenedFiles.shared.plugin = self
    }

    /// El visor terminó de cargar: recibe los archivos que llegaron mientras abría.
    @objc func ready(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            self.ready = true
            call.resolve(["files": OpenedFiles.shared.takePending()])
        }
    }

    private func presentPrint(_ formatter: UIPrintFormatter, name: String, call: CAPPluginCall) {
        let ctrl = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = name
        ctrl.printInfo = info
        ctrl.printFormatter = formatter
        let done: UIPrintInteractionController.CompletionHandler = { _, completed, error in
            if let error = error { call.reject(error.localizedDescription) } else { call.resolve(["printed": completed]) }
        }
        if UIDevice.current.userInterfaceIdiom == .pad, let view = bridge?.viewController?.view {
            let r = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            ctrl.present(from: r, in: view, animated: true, completionHandler: done)
        } else {
            ctrl.present(animated: true, completionHandler: done)
        }
    }

    /// window.print() del visor: imprime la página con sus estilos de impresión (@media print).
    @objc func print(_ call: CAPPluginCall) {
        DispatchQueue.main.async {
            guard let web = self.bridge?.webView else { call.reject("Sin visor"); return }
            self.presentPrint(web.viewPrintFormatter(), name: call.getString("name") ?? "TRONCO DICOM", call: call)
        }
    }

    /// Imprime una página HTML aparte (por ejemplo, el código QR del estudio).
    @objc func printHtml(_ call: CAPPluginCall) {
        guard let html = call.getString("html") else { call.reject("Falta el HTML"); return }
        DispatchQueue.main.async {
            let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
            web.navigationDelegate = self
            self.printWebView = web
            self.printCall = call
            web.loadHTMLString(html, baseURL: nil)
        }
    }

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView === printWebView, let call = printCall else { return }
        printCall = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            self.presentPrint(webView.viewPrintFormatter(), name: "Código QR", call: call)
            self.printWebView = nil
        }
    }

    /// Abre WhatsApp, el correo, Gmail o un sitio web fuera de la app.
    @objc func openExternal(_ call: CAPPluginCall) {
        guard let s = call.getString("url"), let url = URL(string: s) else { call.reject("Dirección no válida"); return }
        DispatchQueue.main.async {
            UIApplication.shared.open(url, options: [:]) { ok in
                if ok { call.resolve() } else { call.reject("No hay ninguna app para abrir esta dirección.") }
            }
        }
    }

    @objc func getLock(_ call: CAPPluginCall) {
        call.resolve(["enabled": AppLock.shared.enabled, "biometry": AppLock.biometryName()])
    }

    /// Activa o desactiva el bloqueo. Siempre pide Face ID / Touch ID / código para confirmar el cambio.
    @objc func setLock(_ call: CAPPluginCall) {
        let want = call.getBool("enabled") ?? false
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else {
            call.reject("Este iPhone/iPad no tiene código de desbloqueo configurado. Configúralo en Ajustes → Face ID y código.")
            return
        }
        let reason = want ? "Activar el bloqueo de TRONCO DICOM" : "Desactivar el bloqueo de TRONCO DICOM"
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { ok, error in
            DispatchQueue.main.async {
                if ok {
                    AppLock.shared.enabled = want
                    call.resolve(["enabled": want, "biometry": AppLock.biometryName()])
                } else {
                    call.reject(error?.localizedDescription ?? "No se confirmó la identidad.")
                }
            }
        }
    }
}
