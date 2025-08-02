import Foundation

class Alarm: Codable {
    let uuid: UUID
    var date: Date
    var enabled: Bool
    var snoozeEnabled: Bool
    var repeatWeekdays: [Int]
    var mediaID: String
    var mediaLabel: String
    var label: String
    
    // MARK: - AI Content Properties
    var voiceID: String
    var voiceName: String
    var customPrompt: String
    var contentType: AlarmContentType
    var isAIEnabled: Bool
    var lastGeneratedContent: String?
    var lastGeneratedAudioPath: String?
    
    convenience init() {
        self.init(uuid: UUID(), date: Date(), enabled: true, snoozeEnabled: false, repeatWeekdays: [], mediaID: "", mediaLabel: "bell", label: "Alarm", voiceID: "default", voiceName: "Default Voice", customPrompt: "Good morning! Here's your daily wake-up message.", contentType: .greeting, isAIEnabled: false)
    }
    
    init(uuid: UUID, date: Date, enabled: Bool, snoozeEnabled: Bool, repeatWeekdays: [Int], mediaID: String, mediaLabel: String, label: String, voiceID: String = "default", voiceName: String = "Default Voice", customPrompt: String = "Good morning! Here's your daily wake-up message.", contentType: AlarmContentType = .greeting, isAIEnabled: Bool = false, lastGeneratedContent: String? = nil, lastGeneratedAudioPath: String? = nil) {
        self.uuid = uuid
        self.date = date
        self.enabled = enabled
        self.snoozeEnabled = snoozeEnabled
        self.repeatWeekdays = repeatWeekdays
        self.mediaID = mediaID
        self.mediaLabel = mediaLabel
        self.label = label
        self.voiceID = voiceID
        self.voiceName = voiceName
        self.customPrompt = customPrompt
        self.contentType = contentType
        self.isAIEnabled = isAIEnabled
        self.lastGeneratedContent = lastGeneratedContent
        self.lastGeneratedAudioPath = lastGeneratedAudioPath
    }
    
    enum CodingKeys: CodingKey {
        case uuid
        case date
        case enabled
        case snoozeEnabled
        case repeatWeekdays
        case mediaID
        case mediaLabel
        case label
        case voiceID
        case voiceName
        case customPrompt
        case contentType
        case isAIEnabled
        case lastGeneratedContent
        case lastGeneratedAudioPath
    }
    
    required init(from decoder: Decoder) throws {
        let container: KeyedDecodingContainer<Alarm.CodingKeys> = try decoder.container(keyedBy: Alarm.CodingKeys.self)
        
        self.uuid = try container.decode(UUID.self, forKey: Alarm.CodingKeys.uuid)
        self.date = try container.decode(Date.self, forKey: Alarm.CodingKeys.date)
        self.enabled = try container.decode(Bool.self, forKey: Alarm.CodingKeys.enabled)
        self.snoozeEnabled = try container.decode(Bool.self, forKey: Alarm.CodingKeys.snoozeEnabled)
        self.repeatWeekdays = try container.decode([Int].self, forKey: Alarm.CodingKeys.repeatWeekdays)
        self.mediaID = try container.decode(String.self, forKey: Alarm.CodingKeys.mediaID)
        self.mediaLabel = try container.decode(String.self, forKey: Alarm.CodingKeys.mediaLabel)
        self.label = try container.decode(String.self, forKey: Alarm.CodingKeys.label)
        
        // New properties with default values for backward compatibility
        self.voiceID = try container.decodeIfPresent(String.self, forKey: Alarm.CodingKeys.voiceID) ?? "default"
        self.voiceName = try container.decodeIfPresent(String.self, forKey: Alarm.CodingKeys.voiceName) ?? "Default Voice"
        self.customPrompt = try container.decodeIfPresent(String.self, forKey: Alarm.CodingKeys.customPrompt) ?? "Good morning! Here's your daily wake-up message."
        self.contentType = try container.decodeIfPresent(AlarmContentType.self, forKey: Alarm.CodingKeys.contentType) ?? .greeting
        self.isAIEnabled = try container.decodeIfPresent(Bool.self, forKey: Alarm.CodingKeys.isAIEnabled) ?? false
        self.lastGeneratedContent = try container.decodeIfPresent(String.self, forKey: Alarm.CodingKeys.lastGeneratedContent)
        self.lastGeneratedAudioPath = try container.decodeIfPresent(String.self, forKey: Alarm.CodingKeys.lastGeneratedAudioPath)
    }
    
    func encode(to encoder: Encoder) throws {
        var container: KeyedEncodingContainer<Alarm.CodingKeys> = encoder.container(keyedBy: Alarm.CodingKeys.self)
        
        try container.encode(self.uuid, forKey: Alarm.CodingKeys.uuid)
        try container.encode(self.date, forKey: Alarm.CodingKeys.date)
        try container.encode(self.enabled, forKey: Alarm.CodingKeys.enabled)
        try container.encode(self.snoozeEnabled, forKey: Alarm.CodingKeys.snoozeEnabled)
        try container.encode(self.repeatWeekdays, forKey: Alarm.CodingKeys.repeatWeekdays)
        try container.encode(self.mediaID, forKey: Alarm.CodingKeys.mediaID)
        try container.encode(self.mediaLabel, forKey: Alarm.CodingKeys.mediaLabel)
        try container.encode(self.label, forKey: Alarm.CodingKeys.label)
        try container.encode(self.voiceID, forKey: Alarm.CodingKeys.voiceID)
        try container.encode(self.voiceName, forKey: Alarm.CodingKeys.voiceName)
        try container.encode(self.customPrompt, forKey: Alarm.CodingKeys.customPrompt)
        try container.encode(self.contentType, forKey: Alarm.CodingKeys.contentType)
        try container.encode(self.isAIEnabled, forKey: Alarm.CodingKeys.isAIEnabled)
        try container.encodeIfPresent(self.lastGeneratedContent, forKey: Alarm.CodingKeys.lastGeneratedContent)
        try container.encodeIfPresent(self.lastGeneratedAudioPath, forKey: Alarm.CodingKeys.lastGeneratedAudioPath)
    }
}

extension Alarm {
    var formattedTime: String {
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "h:mm a"
        return dateFormatter.string(from: self.date)
    }
}

// MARK: - Alarm Content Types
enum AlarmContentType: String, Codable, CaseIterable {
    case greeting = "greeting"
    case weather = "weather"
    case news = "news"
    case motivational = "motivational"
    case custom = "custom"
    
    var displayName: String {
        switch self {
        case .greeting:
            return "Greeting"
        case .weather:
            return "Weather Update"
        case .news:
            return "News Brief"
        case .motivational:
            return "Motivational Quote"
        case .custom:
            return "Custom Content"
        }
    }
}

// MARK: - Voice Model
struct AlarmVoice: Codable {
    let id: String
    let name: String
    let isLocked: Bool
    let language: String
    let gender: String
    
    static let defaultVoice = AlarmVoice(id: "default", name: "Default Voice", isLocked: false, language: "en-US", gender: "neutral")
}

extension Alarm {
    static let changeReasonKey = "reason"
    static let newValueKey = "newValue"
    static let oldValueKey = "oldValue"
    static let updated = "updated"
    static let added = "added"
    static let removed = "removed"
    
    /// Get the expected audio file path for this alarm
    var expectedAudioFilePath: String {
        let documentsPath = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first!
        let soundsPath = documentsPath.appendingPathComponent("Sounds")
        return soundsPath.appendingPathComponent("\(uuid.uuidString).mp3").path
    }
    
    /// Check if AI-generated audio file exists
    var hasGeneratedAudio: Bool {
        return FileManager.default.fileExists(atPath: expectedAudioFilePath)
    }
    
    /// Get the sound name to use for notifications
    var notificationSoundName: String {
        if isAIEnabled && hasGeneratedAudio {
            return "\(uuid.uuidString).mp3"
        } else {
            return "\(mediaLabel).mp3"
        }
    }
}
