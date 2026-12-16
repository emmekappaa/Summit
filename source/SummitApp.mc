using Toybox.Application as App;
using Toybox.WatchUi as Ui;

class SummitApp extends App.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() {
        return [ new SummitView() ];
    }

    function onSettingsChanged() {
        Ui.requestUpdate();
    }
}
