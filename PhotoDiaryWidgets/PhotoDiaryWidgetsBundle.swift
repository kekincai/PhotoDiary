import WidgetKit
import SwiftUI

@main
struct PhotoDiaryWidgetsBundle: WidgetBundle {
    var body: some Widget {
        OnThisDayWidget()
        WriteTodayWidget()
        WriteDiaryControl()
    }
}

/// 小组件按 App 里选的界面语言显示（快照里带着）；没有快照时跟系统。
enum WidgetLanguage {
    static func apply(_ code: String?) {
        guard let code, let bundle = Bundle.language(code) else { return }
        Bundle.app = bundle
        let locale = Locale.interface(code)
        Locale.app = locale
        DiaryDates.locale = locale
    }
}
