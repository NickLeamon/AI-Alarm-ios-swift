import UIKit

/// ThemeManager provides centralized color and theming management for the app
class ThemeManager {
    static let shared = ThemeManager()
    
    private init() {}
    
    /// Apply the global theme to the application
    func applyGlobalTheme(to window: UIWindow?) {
        window?.tintColor = UIColor.secondaryColor
    }
}

/// UIColor extension for centralized color definitions
extension UIColor {
    /// The primary secondary color for the app - replaces all red usage
    static let secondaryColor = UIColor(red: 79/255, green: 70/255, blue: 229/255, alpha: 1)
    
    /// Dynamic secondary color that adapts to light/dark mode if needed
    @available(iOS 13.0, *)
    static let dynamicSecondaryColor = UIColor { traitCollection in
        switch traitCollection.userInterfaceStyle {
        case .dark:
            // Slightly lighter version for dark mode for better contrast
            return UIColor(red: 99/255, green: 90/255, blue: 249/255, alpha: 1)
        default:
            return UIColor.secondaryColor
        }
    }
    
    /// Destructive action color - keeping red for delete actions per iOS conventions
    /// This can be customized later if design requires it
    static let destructiveColor = UIColor.systemRed
}