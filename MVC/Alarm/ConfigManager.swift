import Foundation

/// ConfigManager handles environment variables and configuration settings
class ConfigManager {
    static let shared = ConfigManager()
    
    private init() {}
    
    // MARK: - API Configuration
    
    /// Grok API key for content generation
    var grokAPIKey: String {
        return ProcessInfo.processInfo.environment["GROK_API_KEY"] ?? ""
    }
    
    /// Speechify API token for text-to-speech
    var speechifyToken: String {
        return ProcessInfo.processInfo.environment["SPEECHIFY_TOKEN"] ?? ""
    }
    
    /// Base URL for Grok API
    var grokBaseURL: String {
        return ProcessInfo.processInfo.environment["GROK_BASE_URL"] ?? "https://api.x.ai"
    }
    
    /// Base URL for Speechify API
    var speechifyBaseURL: String {
        return ProcessInfo.processInfo.environment["SPEECHIFY_BASE_URL"] ?? "https://api.speechify.com"
    }
    
    // MARK: - App Configuration
    
    /// Number of days to keep audio files before cleanup
    var audioFileRetentionDays: Int {
        if let daysString = ProcessInfo.processInfo.environment["AUDIO_RETENTION_DAYS"],
           let days = Int(daysString) {
            return days
        }
        return 7 // Default to 7 days
    }
    
    /// Maximum number of audio files to keep per alarm
    var maxAudioFilesPerAlarm: Int {
        if let maxString = ProcessInfo.processInfo.environment["MAX_AUDIO_FILES"],
           let max = Int(maxString) {
            return max
        }
        return 10 // Default to 10 files
    }
    
    /// Background task identifier for prefetch
    var prefetchTaskIdentifier: String {
        return "com.app.alarm.prefetch"
    }
    
    /// Background task identifier for cleanup
    var cleanupTaskIdentifier: String {
        return "com.app.alarm.cleanup"
    }
    
    // MARK: - Validation
    
    /// Check if all required API keys are present
    var hasValidAPIConfiguration: Bool {
        return !grokAPIKey.isEmpty && !speechifyToken.isEmpty
    }
    
    /// Get missing configuration keys
    var missingConfigurationKeys: [String] {
        var missing: [String] = []
        
        if grokAPIKey.isEmpty {
            missing.append("GROK_API_KEY")
        }
        
        if speechifyToken.isEmpty {
            missing.append("SPEECHIFY_TOKEN")
        }
        
        return missing
    }
}