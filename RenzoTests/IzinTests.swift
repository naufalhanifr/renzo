import Foundation
import Testing

@Test func alasanIzinTerisi() {
    for kunci in ["NSCameraUsageDescription", "NSFaceIDUsageDescription"] {
        #expect((Bundle.main.infoDictionary?[kunci] as? String)?.hasPrefix("Renzo memakai") == true)
    }
}
