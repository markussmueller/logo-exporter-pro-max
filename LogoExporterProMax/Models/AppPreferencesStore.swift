import Foundation

struct AppPreferencesStore {
    var defaults: UserDefaults = .standard
    
    private enum Key {
        static let colorVariants = "savedColorVariants"
        static let brandColors = "savedBrandColors"
        static let exportFolderPath = "selectedExportFolderPath"
        static let lockSVGForegroundColors = "lockSVGForegroundColors"
    }
    
    func saveColorVariants(_ colorVariants: [ColorVariant]) {
        guard let encoded = try? JSONEncoder().encode(colorVariants) else {
            return
        }
        
        defaults.set(encoded, forKey: Key.colorVariants)
    }
    
    func loadColorVariants() -> [ColorVariant] {
        guard let data = defaults.data(forKey: Key.colorVariants),
              let savedVariants = try? JSONDecoder().decode([ColorVariant].self, from: data) else {
            return []
        }
        
        return savedVariants
    }
    
    func saveBrandColors(_ brandColors: [BrandColor]) {
        guard let encoded = try? JSONEncoder().encode(brandColors) else {
            return
        }
        
        defaults.set(encoded, forKey: Key.brandColors)
    }
    
    func loadBrandColors() -> [BrandColor] {
        guard let data = defaults.data(forKey: Key.brandColors),
              let savedColors = try? JSONDecoder().decode([BrandColor].self, from: data) else {
            return []
        }
        
        return savedColors
    }
    
    func saveSelectedExportFolder(_ exportFolder: URL?) {
        if let exportFolder {
            defaults.set(exportFolder.path, forKey: Key.exportFolderPath)
        } else {
            defaults.removeObject(forKey: Key.exportFolderPath)
        }
    }
    
    func loadSelectedExportFolder() -> URL? {
        guard let savedPath = defaults.string(forKey: Key.exportFolderPath) else {
            return nil
        }
        
        return URL(fileURLWithPath: savedPath)
    }
    
    func saveLockSVGForegroundColors(_ isLocked: Bool) {
        defaults.set(isLocked, forKey: Key.lockSVGForegroundColors)
    }
    
    func loadLockSVGForegroundColors() -> Bool {
        defaults.bool(forKey: Key.lockSVGForegroundColors)
    }
}
