import Foundation
import RenzoUI
import Testing

@Test func konfigurasiAppSesuaiPRD() {
    let info = Bundle.main.infoDictionary ?? [:]
    #expect(Bundle.main.bundleIdentifier == "com.evorastudio.renzo")
    #expect(info["MinimumOSVersion"] as? String == "27.0")
    #expect(info["UIDeviceFamily"] as? [Int] == [1])
    #expect(info["UIUserInterfaceStyle"] as? String == "Light")
    let orientasi = info["UISupportedInterfaceOrientations~iphone"] ?? info["UISupportedInterfaceOrientations"]
    #expect(orientasi as? [String] == ["UIInterfaceOrientationPortrait"])
    let ikon = (info["CFBundleIcons"] as? [String: Any])?["CFBundlePrimaryIcon"] as? [String: Any]
    #expect(ikon?["CFBundleIconName"] as? String == "AppIcon")
}

@Test func yangBaruMemuatVersiApp() {
    #expect(yangBaru.first?.versi == Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String)
}
