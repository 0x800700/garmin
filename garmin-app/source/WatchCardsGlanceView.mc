import Toybox.Application.Storage;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

(:glance)
class WatchCardsGlanceView extends WatchUi.GlanceView {
    function initialize() {
        GlanceView.initialize();
    }

    function onUpdate(dc as Dc) as Void {
        var h = dc.getHeight();
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(
            0,
            h / 2 - 26,
            Graphics.FONT_GLANCE,
            "LOYALTY CARDS",
            Graphics.TEXT_JUSTIFY_LEFT
        );

        var cards = Storage.getValue("cards_cache");
        var summary = "+ Choose Loyalty";
        if (cards instanceof Array) {
            var arr = cards as Array;
            if (arr.size() > 0) {
                summary = "";
                var limit = (arr.size() < 3) ? arr.size() : 3;
                for (var i = 0; i < limit; i++) {
                    var item = arr[i];
                    if (item instanceof Dictionary) {
                        var lbl = (item as Dictionary)["label"];
                        if (lbl instanceof String) {
                            if (summary.length() > 0) {
                                summary = summary + " · ";
                            }
                            summary = summary + (lbl as String);
                        }
                    }
                }
                if (arr.size() > 3) {
                    summary = summary + " +" + (arr.size() - 3).toString();
                }
            }
        }

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(
            0,
            h / 2 + 2,
            Graphics.FONT_GLANCE,
            summary,
            Graphics.TEXT_JUSTIFY_LEFT
        );
    }
}
