import Foundation
import BackgroundTasks

/// BackgroundTaskScheduler wraps BGTaskScheduler functionality for alarm prefetch tasks
class BackgroundTaskScheduler {
    static let shared = BackgroundTaskScheduler()
    
    private let config = ConfigManager.shared
    private var registeredTasks: Set<String> = []
    
    private init() {}
    
    // MARK: - Task Registration
    
    /// Register background task handlers in AppDelegate
    func registerTaskHandlers() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: config.prefetchTaskIdentifier,
            using: nil
        ) { task in
            self.handlePrefetchTask(task as! BGProcessingTask)
        }
        
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: config.cleanupTaskIdentifier,
            using: nil
        ) { task in
            self.handleCleanupTask(task as! BGProcessingTask)
        }
        
        print("Background task handlers registered")
    }
    
    // MARK: - Prefetch Task Scheduling
    
    /// Schedule a prefetch task for a specific alarm
    func schedulePrefetchTask(for alarm: Alarm) -> Result<Void, BackgroundTaskError> {
        guard alarm.isAIEnabled else {
            return .success(()) // No prefetch needed for non-AI alarms
        }
        
        let prefetchTime = alarm.date.addingTimeInterval(-60) // 1 minute before alarm
        
        // Don't schedule if prefetch time is in the past
        guard prefetchTime > Date() else {
            return .failure(.pastDate)
        }
        
        let taskIdentifier = "\(config.prefetchTaskIdentifier).\(alarm.uuid.uuidString)"
        
        let request = BGProcessingTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = prefetchTime
        request.requiresNetworkConnectivity = true
        request.requiresExternalPower = false
        
        do {
            try BGTaskScheduler.shared.submit(request)
            registeredTasks.insert(taskIdentifier)
            print("Scheduled prefetch task for alarm \(alarm.uuid.uuidString) at \(prefetchTime)")
            return .success(())
        } catch {
            print("Failed to schedule prefetch task: \(error)")
            return .failure(.schedulingFailed(error))
        }
    }
    
    /// Cancel prefetch task for a specific alarm
    func cancelPrefetchTask(for alarm: Alarm) {
        let taskIdentifier = "\(config.prefetchTaskIdentifier).\(alarm.uuid.uuidString)"
        BGTaskScheduler.shared.cancelTask(withIdentifier: taskIdentifier)
        registeredTasks.remove(taskIdentifier)
        print("Cancelled prefetch task for alarm \(alarm.uuid.uuidString)")
    }
    
    /// Schedule periodic cleanup task
    func scheduleCleanupTask() -> Result<Void, BackgroundTaskError> {
        let request = BGProcessingTaskRequest(identifier: config.cleanupTaskIdentifier)
        request.earliestBeginDate = Date().addingTimeInterval(24 * 60 * 60) // Next day
        request.requiresNetworkConnectivity = false
        request.requiresExternalPower = false
        
        do {
            try BGTaskScheduler.shared.submit(request)
            print("Scheduled cleanup task for next day")
            return .success(())
        } catch {
            print("Failed to schedule cleanup task: \(error)")
            return .failure(.schedulingFailed(error))
        }
    }
    
    // MARK: - Task Handlers
    
    private func handlePrefetchTask(_ task: BGProcessingTask) {
        print("Background prefetch task started: \(task.identifier)")
        
        // Extract alarm UUID from task identifier
        let alarmUUIDString = String(task.identifier.suffix(36)) // UUID length
        guard let alarmUUID = UUID(uuidString: alarmUUIDString) else {
            print("Invalid alarm UUID in task identifier")
            task.setTaskCompleted(success: false)
            return
        }
        
        // Find the alarm
        guard let alarm = Store.shared.alarms.getAlarm(ByUUIDStr: alarmUUIDString) else {
            print("Alarm not found for UUID: \(alarmUUIDString)")
            task.setTaskCompleted(success: false)
            return
        }
        
        // Set expiration handler
        task.expirationHandler = {
            print("Prefetch task expired")
            AudioPrefetcher.shared.cancelCurrentOperation()
            task.setTaskCompleted(success: false)
        }
        
        // Perform prefetch
        AudioPrefetcher.shared.prefetchAudio(for: alarm) { result in
            switch result {
            case .success:
                print("Prefetch completed successfully for alarm \(alarmUUIDString)")
                task.setTaskCompleted(success: true)
            case .failure(let error):
                print("Prefetch failed for alarm \(alarmUUIDString): \(error)")
                task.setTaskCompleted(success: false)
            }
            
            // Remove from registered tasks
            self.registeredTasks.remove(task.identifier)
        }
    }
    
    private func handleCleanupTask(_ task: BGProcessingTask) {
        print("Background cleanup task started")
        
        task.expirationHandler = {
            print("Cleanup task expired")
            task.setTaskCompleted(success: false)
        }
        
        StorageManager.shared.cleanupOldAudioFiles { result in
            switch result {
            case .success(let cleanupResult):
                print("Cleanup completed: deleted \(cleanupResult.deletedFiles) files, freed \(cleanupResult.formattedSize)")
                task.setTaskCompleted(success: true)
            case .failure(let error):
                print("Cleanup failed: \(error)")
                task.setTaskCompleted(success: false)
            }
            
            // Schedule next cleanup
            _ = self.scheduleCleanupTask()
        }
    }
    
    // MARK: - Utility Methods
    
    /// Get all pending background tasks
    func getPendingTasks(completion: @escaping ([BGTaskRequest]) -> Void) {
        BGTaskScheduler.shared.getPendingTaskRequests { requests in
            completion(requests)
        }
    }
    
    /// Cancel all prefetch tasks
    func cancelAllPrefetchTasks() {
        let prefetchTasks = registeredTasks.filter { $0.contains(config.prefetchTaskIdentifier) }
        for taskId in prefetchTasks {
            BGTaskScheduler.shared.cancelTask(withIdentifier: taskId)
            registeredTasks.remove(taskId)
        }
        print("Cancelled all prefetch tasks")
    }
}

// MARK: - Error Types
enum BackgroundTaskError: LocalizedError {
    case pastDate
    case schedulingFailed(Error)
    case invalidTaskIdentifier
    
    var errorDescription: String? {
        switch self {
        case .pastDate:
            return "Cannot schedule task for past date"
        case .schedulingFailed(let error):
            return "Failed to schedule background task: \(error.localizedDescription)"
        case .invalidTaskIdentifier:
            return "Invalid task identifier format"
        }
    }
}