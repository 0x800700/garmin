import Toybox.Lang;
import Toybox.WatchUi;

class WatchCardsDelegate extends WatchUi.BehaviorDelegate {
    private var _view as WatchCardsView;

    function initialize(view as WatchCardsView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onTap(clickEvent as WatchUi.ClickEvent) as Boolean {
        var coords = clickEvent.getCoordinates();
        if (coords.size() >= 2) {
            return _view.handleTap(coords[0], coords[1]);
        }
        return false;
    }

    function onSwipe(swipeEvent as WatchUi.SwipeEvent) as Boolean {
        var dir = swipeEvent.getDirection();
        var mode = _view.getMode();
        if (mode == WatchCardsView.MODE_CARDS) {
            if (dir == WatchUi.SWIPE_UP) {
                _view.moveDown();
                return true;
            } else if (dir == WatchUi.SWIPE_DOWN) {
                _view.moveUp();
                return true;
            }
        } else if (dir == WatchUi.SWIPE_RIGHT) {
            return onBack();
        }
        return false;
    }

    function onSelect() as Boolean {
        var mode = _view.getMode();
        if (mode == WatchCardsView.MODE_CARDS) {
            _view.activateSelected();
        } else if (mode == WatchCardsView.MODE_CHOOSE_LOYALTY) {
            _view.refreshFromServer();
        } else if (mode == WatchCardsView.MODE_CONFIRM_ACTION) {
            _view.decideCurrentAction("approve");
        } else {
            _view.closeScanMode();
        }
        return true;
    }

    function onBack() as Boolean {
        var mode = _view.getMode();
        if (mode == WatchCardsView.MODE_SCAN) {
            _view.closeScanMode();
            return true;
        }
        if (mode == WatchCardsView.MODE_CHOOSE_LOYALTY) {
            _view.closeChooseLoyalty();
            return true;
        }
        if (mode == WatchCardsView.MODE_CONFIRM_ACTION) {
            _view.closeConfirmMode();
            return true;
        }
        return false;
    }

    function onNextPage() as Boolean {
        if (_view.getMode() == WatchCardsView.MODE_CARDS) {
            _view.moveDown();
            return true;
        }
        return false;
    }

    function onPreviousPage() as Boolean {
        if (_view.getMode() == WatchCardsView.MODE_CARDS) {
            _view.moveUp();
            return true;
        }
        return false;
    }

    function onMenu() as Boolean {
        var menu = new WatchUi.Menu2({:title => "WatchCards"});
        menu.addItem(new WatchUi.MenuItem("Choose Loyalty", "Show QR to add cards", :choose, null));
        menu.addItem(new WatchUi.MenuItem("Sync Cards", "Refresh from Railway", :sync, null));
        menu.addItem(new WatchUi.MenuItem("Reset Watch", "New device token", :reset, null));
        WatchUi.pushView(menu, new WatchCardsMenuDelegate(_view), WatchUi.SLIDE_UP);
        return true;
    }
}

class WatchCardsMenuDelegate extends WatchUi.Menu2InputDelegate {
    private var _view as WatchCardsView;

    function initialize(view as WatchCardsView) {
        Menu2InputDelegate.initialize();
        _view = view;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        if (id == :choose) {
            _view.openChooseLoyalty();
        } else if (id == :sync) {
            _view.refreshFromServer();
        } else if (id == :reset) {
            _view.resetAndRepair();
        }
    }
}
