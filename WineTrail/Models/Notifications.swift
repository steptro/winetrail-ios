import Foundation

extension Notification.Name {
    /// Posted when a tasting is created, updated, or deleted.
    /// Observers should refresh their tasting-related data.
    static let tastingDidChange = Notification.Name("tastingDidChange")

    /// Posted when friend requests change (e.g. new incoming request via silent push).
    /// Observers should refresh friend request counts and lists.
    static let friendRequestsDidChange = Notification.Name("friendRequestsDidChange")

    /// Posted when the set of wines the user is tagged in changes (e.g. new tag via silent push).
    /// Observers should refresh the tagged-wines count/list.
    static let taggedWinesDidChange = Notification.Name("taggedWinesDidChange")

    /// Posted when the set of blocked users changes (a user was blocked or unblocked).
    /// Observers should re-filter any content originating from blocked users.
    static let blockedUsersDidChange = Notification.Name("blockedUsersDidChange")

    /// Posted when a cellar item is added, edited, drunk or removed outside the cellar screen
    /// (e.g. from a wine's detail sheet). The cellar list should reload.
    static let cellarDidChange = Notification.Name("cellarDidChange")
}
