import SwiftUI
#if canImport(UIKit)
import UIKit

struct TabBarControllerAccessor: UIViewControllerRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        // Defer to allow hierarchy to be attached
        DispatchQueue.main.async {
            attachDelegateIfNeeded(from: controller, coordinator: context.coordinator)
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        // Ensure delegate remains attached if hierarchy changes
        DispatchQueue.main.async {
            attachDelegateIfNeeded(from: uiViewController, coordinator: context.coordinator)
        }
    }

    private func attachDelegateIfNeeded(from viewController: UIViewController, coordinator: Coordinator) {
        // Walk up the hierarchy to find the UITabBarController
        var parent: UIViewController? = viewController.parent
        while let current = parent, !(current is UITabBarController) {
            parent = current.parent
        }
        var tabBarController: UITabBarController? = (parent as? UITabBarController) ?? viewController.tabBarController

        // Fallback: search from key window's rootViewController
        if tabBarController == nil {
            if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let window = scene.windows.first(where: { $0.isKeyWindow }),
               let root = window.rootViewController {
                tabBarController = findTabBarController(from: root)
            }
        }

        guard let resolved = tabBarController else {
            print("[TabBarAccessor] UITabBarController not found yet.")
            return
        }
        if resolved.delegate !== coordinator {
            print("[TabBarAccessor] Attaching delegate to UITabBarController")
            coordinator.previousDelegate = resolved.delegate
            resolved.delegate = coordinator
            coordinator.lastSelectedIndex = resolved.selectedIndex
        }
        // Attach tap recognizer once to detect re-taps on the same tab item
        // Keep a weak reference for diagnostics if needed
        coordinator.tabBarController = resolved
        // Ensure initial appearance matches current selected tab
        coordinator.applyAppearance(for: resolved.selectedIndex, in: resolved)
        // Publish tab bar height for SwiftUI overlays that must sit above it
        let height = resolved.tabBar.frame.size.height
        NotificationCenter.default.post(name: NSNotification.Name("TabBarHeightDidChange"), object: nil, userInfo: ["height": height])
    }

    private func findTabBarController(from root: UIViewController) -> UITabBarController? {
        if let tab = root as? UITabBarController { return tab }
        for child in root.children {
            if let found = findTabBarController(from: child) { return found }
        }
        if let presented = root.presentedViewController {
            if let found = findTabBarController(from: presented) { return found }
        }
        return nil
    }

    class Coordinator: NSObject, UITabBarControllerDelegate {
        var lastSelectedIndex: Int?
        weak var tabBarController: UITabBarController?
        weak var previousDelegate: UITabBarControllerDelegate?

        fileprivate func applyAppearance(for index: Int, in tabBarController: UITabBarController) {
            let appearance = UITabBarAppearance()
            let tabBar = tabBarController.tabBar
            if index == 2 {
                // Reels: solid black background
                appearance.configureWithOpaqueBackground()
                appearance.backgroundColor = .black
                tabBar.isTranslucent = false
            } else {
                // Other tabs: system default material/blur background
                appearance.configureWithDefaultBackground()
                tabBar.isTranslucent = true
            }
            tabBar.standardAppearance = appearance
            tabBar.scrollEdgeAppearance = appearance
            print("[TabBarAccessor] Applied tab bar appearance for index=\(index)")
        }

        func tabBarController(_ tabBarController: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
            if let index = tabBarController.viewControllers?.firstIndex(of: viewController) {
                // Detect reselection of the same tab
                if index == tabBarController.selectedIndex {
                    print("[TabBarAccessor] shouldSelect re-tap detected on index=\(index)")
                    NotificationCenter.default.post(name: .TabReselected, object: index)
                    if index == 0 { // Home tab index
                        NotificationCenter.default.post(name: .HomeTabReselected, object: nil)
                    }
                }
            }
            // Forward to previous delegate if it implements shouldSelect
            if let result = previousDelegate?.tabBarController?(tabBarController, shouldSelect: viewController) {
                return result
            }
            return true
        }

        func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
            let index = tabBarController.selectedIndex
            // Apply instance-level appearance based on selected tab
            applyAppearance(for: index, in: tabBarController)
            // Re-publish height in case it changed (rotation, device, etc.)
            let height = tabBarController.tabBar.frame.size.height
            NotificationCenter.default.post(name: NSNotification.Name("TabBarHeightDidChange"), object: nil, userInfo: ["height": height])
            // Additional safety: emit reselection if same index selected again
            if let last = lastSelectedIndex, last == index {
                print("[TabBarAccessor] didSelect re-tap detected on index=\(index)")
                NotificationCenter.default.post(name: .TabReselected, object: index)
                if index == 0 {
                    NotificationCenter.default.post(name: .HomeTabReselected, object: nil)
                }
            }
            lastSelectedIndex = index
            // Forward to previous delegate if it implements didSelect
            previousDelegate?.tabBarController?(tabBarController, didSelect: viewController)
        }
    }
}
#endif


