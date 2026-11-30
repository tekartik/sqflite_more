/// Tells the other tabs of the web app that the database changed: nothing
/// off the web.
void exp1NotifyOtherTabs() {}

/// Emits when another tab of the web app changed the database: never off the
/// web.
Stream<void> get exp1OnOtherTabChange => const Stream<void>.empty();
