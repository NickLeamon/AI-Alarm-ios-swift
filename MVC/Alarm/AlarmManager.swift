import Foundation
import UserNotifications

/// AlarmManager coordinates alarm scheduling, prefetch tasks, and notification management
class AlarmManager {
    static let shared = AlarmManager()
    
    private let notificationScheduler: NotificationSchedulerDelegate
    private let backgroundTaskScheduler = BackgroundTaskScheduler.shared
    private let audioPrefetcher = AudioPrefetcher.shared
    
    private init() {
        self.notificationScheduler = NotificationScheduler()
    }
    
    // MARK: - Alarm Management
    
    /// Schedule an alarm with prefetch if AI is enabled
    func scheduleAlarm(_ alarm: Alarm) -> Result<Void, AlarmManagerError> {
        print("Scheduling alarm \(alarm.uuid.uuidString) for \(alarm.formattedTime)")
        
        // Schedule the notification
        let soundName = alarm.isAIEnabled ? alarm.uuid.uuidString : alarm.mediaLabel
        notificationScheduler.setNotification(
            date: alarm.date,
            ringtoneName: soundName,
            repeatWeekdays: alarm.repeatWeekdays,
            snoozeEnabled: alarm.snoozeEnabled,
            onSnooze: false,
            uuid: alarm.uuid.uuidString
        )
        
        // Schedule prefetch task if AI is enabled
        if alarm.isAIEnabled {
            switch backgroundTaskScheduler.schedulePrefetchTask(for: alarm) {
            case .success:
                print("Prefetch task scheduled for alarm \(alarm.uuid.uuidString)")
            case .failure(let error):
                print("Failed to schedule prefetch task: \(error)")
                // Continue with notification scheduling even if prefetch fails
            }
        }
        
        return .success(())
    }
    
    /// Update an existing alarm
    func updateAlarm(_ alarm: Alarm) -> Result<Void, AlarmManagerError> {
        print("Updating alarm \(alarm.uuid.uuidString)")
        
        // Cancel existing notification and prefetch
        cancelAlarm(alarm)
        
        // Reschedule if alarm is enabled
        if alarm.enabled {
            return scheduleAlarm(alarm)
        }
        
        return .success(())
    }
    
    /// Cancel an alarm's notification and prefetch tasks
    func cancelAlarm(_ alarm: Alarm) {
        print("Cancelling alarm \(alarm.uuid.uuidString)")
        
        notificationScheduler.cancelNotification(ByUUIDStr: alarm.uuid.uuidString)
        backgroundTaskScheduler.cancelPrefetchTask(for: alarm)
    }
    
    /// Delete an alarm completely
    func deleteAlarm(_ alarm: Alarm) -> Result<Void, AlarmManagerError> {
        print("Deleting alarm \(alarm.uuid.uuidString)")
        
        // Cancel scheduling
        cancelAlarm(alarm)
        
        // Delete associated audio file
        if alarm.isAIEnabled {
            StorageManager.shared.deleteAudioFile(for: alarm) { result in
                switch result {
                case .success:
                    print("Deleted audio file for alarm \(alarm.uuid.uuidString)")
                case .failure(let error):
                    print("Failed to delete audio file: \(error)")
                }
            }
        }
        
        return .success(())
    }
    
    // MARK: - Batch Operations
    
    /// Sync all alarms with their current enabled state
    func syncAllAlarms() {
        let alarms = Store.shared.alarms
        
        // Get all alarm UUIDs
        let alarmUUIDs = (0..<alarms.count).compactMap { index in
            alarms.getAlarm(at: index)?.uuid.uuidString
        }
        
        // Cancel all existing notifications
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        backgroundTaskScheduler.cancelAllPrefetchTasks()
        
        // Reschedule enabled alarms
        for uuidString in alarmUUIDs {
            if let alarm = alarms.getAlarm(ByUUIDStr: uuidString), alarm.enabled {
                _ = scheduleAlarm(alarm)
            }
        }
        
        print("Synced \(alarmUUIDs.count) alarms")
    }
    
    /// Force immediate prefetch for testing
    func forcePrefetch(for alarm: Alarm, completion: @escaping (Result<String, PrefetchError>) -> Void) {
        guard alarm.isAIEnabled else {
            completion(.failure(.aiNotEnabled))
            return
        }
        
        audioPrefetcher.prefetchAudio(for: alarm, completion: completion)
    }
    
    // MARK: - Status and Monitoring
    
    /// Get pending notifications count
    func getPendingNotificationsCount(completion: @escaping (Int) -> Void) {
        UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
            DispatchQueue.main.async {
                completion(requests.count)
            }
        }
    }
    
    /// Get background tasks status
    func getBackgroundTasksStatus(completion: @escaping ([BGTaskRequest]) -> Void) {
        backgroundTaskScheduler.getPendingTasks(completion: completion)
    }
    
    /// Check if an alarm has valid prefetch setup
    func validateAlarmPrefetch(_ alarm: Alarm) -> AlarmValidationResult {
        guard alarm.isAIEnabled else {
            return .success
        }
        
        let config = ConfigManager.shared
        
        if !config.hasValidAPIConfiguration {
            return .missingAPIKeys(config.missingConfigurationKeys)
        }
        
        let prefetchTime = alarm.date.addingTimeInterval(-60)
        if prefetchTime <= Date() {
            return .pastPrefetchTime
        }
        
        return .success
    }
}

// MARK: - Alarm Array Extension
extension Alarms {
    func getAlarm(at index: Int) -> Alarm? {
        guard index >= 0 && index < count else { return nil }
        return alarms[index]
    }
    
    var count: Int {
        return alarms.count
    }
}

// MARK: - Supporting Types
enum AlarmManagerError: LocalizedError {
    case notificationSchedulingFailed(Error)
    case prefetchSchedulingFailed(BackgroundTaskError)
    case alarmNotFound
    
    var errorDescription: String? {
        switch self {
        case .notificationSchedulingFailed(let error):
            return "Failed to schedule notification: \(error.localizedDescription)"
        case .prefetchSchedulingFailed(let error):
            return "Failed to schedule prefetch: \(error.localizedDescription)"
        case .alarmNotFound:
            return "Alarm not found"
        }
    }
}

enum AlarmValidationResult {
    case success
    case missingAPIKeys([String])
    case pastPrefetchTime
    
    var isValid: Bool {
        if case .success = self {
            return true
        }
        return false
    }
    
    var errorMessage: String? {
        switch self {
        case .success:
            return nil
        case .missingAPIKeys(let keys):
            return "Missing API keys: \(keys.joined(separator: ", "))"
        case .pastPrefetchTime:
            return "Prefetch time is in the past"
        }
    }
}