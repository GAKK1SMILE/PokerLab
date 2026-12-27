import Foundation
import SwiftData

// Explicit conformance works with both Xcode and the standalone Swift toolchain,
// which ships the SwiftData framework but does not ship the @Model compiler plug-in.
final class Record: PersistentModel {
    var persistentBackingData: any BackingData<Record> = Record.createBackingData()
    static var schemaMetadata: [Schema.PropertyMetadata] {
        [.init(name: "key", keypath: \Record.key),
         .init(name: "payload", keypath: \Record.payload)]
    }
    var key: String {
        get { getValue(forKey: \.key) }
        set { setValue(forKey: \.key, to: newValue) }
    }
    var payload: Data {
        get { getValue(forKey: \.payload) }
        set { setValue(forKey: \.payload, to: newValue) }
    }
    init(key: String, payload: Data) {
        self.key = key
        self.payload = payload
    }
    init(backingData: any BackingData<Record>) { persistentBackingData = backingData }
}
