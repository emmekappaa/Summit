using Toybox.Application as App;
using Toybox.WatchUi as Ui;

class SummitApp extends App.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    hidden var mView = null;

    function getInitialView() {
        mView = new SummitView();
        return [ mView ];
    }

    function onSettingsChanged() {
        if (mView != null) {
            mView.readSettings();
        }
        Ui.requestUpdate();
    }
}
