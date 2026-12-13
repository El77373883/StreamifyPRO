import Foundation
import UserNotifications
import BackgroundTasks

// MARK: - AVISOS DE CANCIONES NUEVAS
// Cada cierto tiempo (iOS decide cuándo, normalmente varias veces al día)
// la app revisa tu canciones.json y si subiste canciones nuevas manda una notificación.

enum AvisosNuevas {
    static let idTarea = "com.streamify.revisar-nuevas"
    private static let claveVistas = "streamify_claves_vistas"
    private static let urlCatalogo =
        "https://raw.githubusercontent.com/El77373883/StreamifyPRO/main/Sources/canciones.json"

    static var activadas: Bool {
        UserDefaults.standard.object(forKey: "streamify_notificaciones") as? Bool ?? true
    }

    // MARK: Permiso

    static func pedirPermiso() {
        guard activadas else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    // MARK: Tarea en segundo plano

    /// Se llama una sola vez al abrir la app (antes de que termine de arrancar)
    static func registrar() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: idTarea, using: nil) { tarea in
            guard let tarea = tarea as? BGAppRefreshTask else { return }
            manejar(tarea)
        }
    }

    /// Pide a iOS que vuelva a revisar en unas horas
    static func programar() {
        guard activadas else { return }
        let pedido = BGAppRefreshTaskRequest(identifier: idTarea)
        pedido.earliestBeginDate = Date(timeIntervalSinceNow: 2 * 60 * 60)
        try? BGTaskScheduler.shared.submit(pedido)
    }

    private static func manejar(_ tarea: BGAppRefreshTask) {
        programar()
        let trabajo = Task {
            await revisar()
            tarea.setTaskCompleted(success: true)
        }
        tarea.expirationHandler = { trabajo.cancel() }
    }

    // MARK: Revisar catálogo

    private struct Catalogo: Decodable {
        struct Item: Decodable { let titulo: String; let artista: String }
        let canciones: [Item]
    }

    private static func llave(_ titulo: String, _ artista: String) -> String {
        "\(titulo.lowercased())|\(artista.lowercased())"
    }

    private static var vistas: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: claveVistas) ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: claveVistas) }
    }

    /// Cuando abres la app: guarda las que ya viste y regresa las nuevas
    /// (las que se agregaron desde la última vez que abriste la app)
    @discardableResult
    static func marcarVistas(_ canciones: [Cancion]) -> [Cancion] {
        guard !canciones.isEmpty else { return [] }
        let anteriores = vistas
        vistas = anteriores.union(canciones.map { llave($0.titulo, $0.artista) })
        guard !anteriores.isEmpty else { return [] } // primera vez: nada es "nuevo"
        let nuevas = canciones.filter { !anteriores.contains(llave($0.titulo, $0.artista)) }
        if !nuevas.isEmpty { avisar(nuevas.map { ($0.titulo, $0.artista) }) }
        return nuevas
    }

    /// Notificación de prueba (Configuración)
    static func probar() {
        pedirPermiso()
        let c = UNMutableNotificationContent()
        c.title = "🔥 Streamify"
        c.body = "¡Así te llegarán los avisos de canciones nuevas!"
        c.sound = .default
        let disparo = UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: disparo)
        )
    }

    private static func avisar(_ nuevas: [(titulo: String, artista: String)]) {
        guard activadas, !nuevas.isEmpty else { return }
        let contenido = UNMutableNotificationContent()
        if nuevas.count == 1, let c = nuevas.first {
            contenido.title = "🔥 Nueva canción en Streamify"
            contenido.body = c.artista.isEmpty ? "\(c.titulo). ¡Escúchala ya!" : "\(c.titulo) — \(c.artista). ¡Escúchala ya!"
        } else {
            contenido.title = "🔥 \(nuevas.count) canciones nuevas en Streamify"
            let lista = nuevas.prefix(3).map { $0.titulo }.joined(separator: ", ")
            contenido.body = nuevas.count > 3 ? "\(lista) y más. ¡Escúchalas ya!" : "\(lista). ¡Escúchalas ya!"
        }
        contenido.sound = .default
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: contenido, trigger: nil)
        )
    }

    static func revisar() async {
        guard activadas,
              var comp = URLComponents(string: urlCatalogo) else { return }
        comp.queryItems = [URLQueryItem(name: "t", value: String(Int(Date().timeIntervalSince1970)))]
        guard let url = comp.url,
              let respuesta = try? await URLSession.shared.data(from: url),
              let catalogo = try? JSONDecoder().decode(Catalogo.self, from: respuesta.0) else { return }

        let anteriores = vistas
        let todas = catalogo.canciones.map { ($0, llave($0.titulo, $0.artista)) }

        // Primera vez: solo se guardan, no se avisa nada
        guard !anteriores.isEmpty else {
            vistas = Set(todas.map { $0.1 })
            return
        }

        let nuevas = todas.filter { !anteriores.contains($0.1) }.map { $0.0 }
        vistas = anteriores.union(todas.map { $0.1 })
        avisar(nuevas.map { ($0.titulo, $0.artista) })
    }
}

// MARK: - Mostrar los avisos aunque la app esté abierta

final class DelegadoAvisos: NSObject, UNUserNotificationCenterDelegate {
    static let compartido = DelegadoAvisos()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }
}
