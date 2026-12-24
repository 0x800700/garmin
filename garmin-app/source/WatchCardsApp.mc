import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class WatchCardsApp extends Application.AppBase {
    private var _api as ApiService;

    function initialize() {
        AppBase.initialize();
        _api = new ApiService();
    }

    function onStart(state as Dictionary?) as Void {
    }

    function onStop(state as Dictionary?) as Void {
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        var view = new WatchCardsView(_api);
        var delegate = new WatchCardsDelegate(view);
        return [view, delegate];
    }

    (:glance)
    function getGlanceView() as [GlanceView] or [GlanceView, GlanceViewDelegate] or Null {
        return [new WatchCardsGlanceView()];
    }
}
