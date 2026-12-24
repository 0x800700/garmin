import Toybox.Application;
import Toybox.Application.Properties;
import Toybox.Application.Storage;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.System;

class ApiService {
    private const KEY_TOKEN = "device_token";
    private const KEY_UID = "device_uid";
    private const KEY_PAIR_QR_SIZE = "pair_qr_size";
    private const KEY_PAIR_QR_BITS = "pair_qr_bits";
    private const KEY_HOST = "host_display";
    private const KEY_CARDS = "cards_cache";
    private const KEY_PENDING_ACTIONS = "pending_actions_cache";
    private const KEY_PAIRED = "is_paired";
    private const KEY_IS_PRO = "is_pro";
    private const KEY_SYNC_VER = "sync_version";

    private var _pairCallback as Method(ok as Boolean, message as String) as Void or Null = null;
    private var _syncCallback as Method(ok as Boolean, message as String) as Void or Null = null;
    private var _actionCallback as Method(ok as Boolean, message as String) as Void or Null = null;

    function getServerUrl() as String {
        try {
            var val = Properties.getValue("serverUrl");
            if (val instanceof String && val.length() > 8) {
                var url = val as String;
                var tail = url.substring(url.length() - 1, url.length());
                if (tail != null && tail.equals("/")) {
                    var trimmed = url.substring(0, url.length() - 1);
                    if (trimmed != null) {
                        return trimmed;
                    }
                }
                return url;
            }
        } catch (ex) {
        }
        return "https://watchcards-production.up.railway.app";
    }

    function getDeviceToken() as String or Null {
        var tok = Storage.getValue(KEY_TOKEN);
        return (tok instanceof String) ? tok : null;
    }

    function getUid() as String or Null {
        var uid = Storage.getValue(KEY_UID);
        return (uid instanceof String) ? uid : null;
    }

    function getPairQrSize() as Number {
        var sz = Storage.getValue(KEY_PAIR_QR_SIZE);
        return (sz instanceof Number) ? (sz as Number) : 0;
    }

    function getPairQrBits() as String or Null {
        var bits = Storage.getValue(KEY_PAIR_QR_BITS);
        return (bits instanceof String) ? (bits as String) : null;
    }

    function getHostDisplay() as String {
        var host = Storage.getValue(KEY_HOST);
        return (host instanceof String) ? host : "watchcards.up.railway.app";
    }

    function isPaired() as Boolean {
        var paired = Storage.getValue(KEY_PAIRED);
        return (paired instanceof Boolean) ? (paired as Boolean) : false;
    }

    function isPro() as Boolean {
        var pro = Storage.getValue(KEY_IS_PRO);
        return (pro instanceof Boolean) ? (pro as Boolean) : false;
    }

    function getSyncVersion() as Number {
        var ver = Storage.getValue(KEY_SYNC_VER);
        return (ver instanceof Number) ? (ver as Number) : 0;
    }

    function getCachedCards() as Array<Dictionary> {
        var cards = Storage.getValue(KEY_CARDS);
        if (cards instanceof Array) {
            return cards as Array<Dictionary>;
        }
        return [] as Array<Dictionary>;
    }

    function getPendingActions() as Array<Dictionary> {
        var actions = Storage.getValue(KEY_PENDING_ACTIONS);
        if (actions instanceof Array) {
            return actions as Array<Dictionary>;
        }
        return [] as Array<Dictionary>;
    }

    function resetPairing() as Void {
        Storage.deleteValue(KEY_TOKEN);
        Storage.deleteValue(KEY_UID);
        Storage.deleteValue(KEY_PAIR_QR_SIZE);
        Storage.deleteValue(KEY_PAIR_QR_BITS);
        Storage.deleteValue(KEY_PAIRED);
        Storage.deleteValue(KEY_CARDS);
        Storage.deleteValue(KEY_PENDING_ACTIONS);
        Storage.deleteValue(KEY_IS_PRO);
        Storage.deleteValue(KEY_SYNC_VER);
    }

    function startChooseLoyalty(callback as Method(ok as Boolean, message as String) as Void) as Void {
        _pairCallback = callback;
        var existingToken = getDeviceToken();
        var settings = System.getDeviceSettings();
        var devName = (settings.partNumber != null) ? settings.partNumber : "Garmin Venu 2";

        if (existingToken == null) {
            var url = getServerUrl() + "/api/pair/start";
            var params = {
                "device_name" => devName
            };
            var options = {
                :method => Communications.HTTP_REQUEST_METHOD_POST,
                :headers => {
                    "Content-Type" => Communications.REQUEST_CONTENT_TYPE_JSON
                },
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            };
            Communications.makeWebRequest(url, params, options, method(:onPairResponse));
        } else {
            var relinkUrl = getServerUrl() + "/api/pair/relink?token=" + existingToken;
            var relinkOptions = {
                :method => Communications.HTTP_REQUEST_METHOD_POST,
                :headers => {
                    "Content-Type" => Communications.REQUEST_CONTENT_TYPE_JSON
                },
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            };
            Communications.makeWebRequest(relinkUrl, {}, relinkOptions, method(:onPairResponse));
        }
    }

    function onPairResponse(responseCode as Number, data as Dictionary or String or Null) as Void {
        if (responseCode == 200 && data instanceof Dictionary) {
            var dict = data as Dictionary;
            var token = dict["device_token"];
            var uid = dict["uid"];
            if (!(uid instanceof String)) {
                uid = dict["pairing_code"];
            }
            var host = dict["host_display"];
            var qrSize = dict["qr_size"];
            var qrBits = dict["qr_bits"];

            if (token instanceof String && uid instanceof String) {
                Storage.setValue(KEY_TOKEN, token);
                Storage.setValue(KEY_UID, uid);
                if (host instanceof String) {
                    Storage.setValue(KEY_HOST, host);
                }
                if (qrSize instanceof Number && qrBits instanceof String) {
                    Storage.setValue(KEY_PAIR_QR_SIZE, qrSize);
                    Storage.setValue(KEY_PAIR_QR_BITS, qrBits);
                }
                if (_pairCallback != null) {
                    _pairCallback.invoke(true, uid as String);
                }
                return;
            }
        }
        if (responseCode == 401) {
            resetPairing();
        }
        if (_pairCallback != null) {
            _pairCallback.invoke(false, "Net err: " + responseCode.toString());
        }
    }

    function syncCards(callback as Method(ok as Boolean, message as String) as Void) as Void {
        _syncCallback = callback;
        var token = getDeviceToken();
        if (token == null) {
            if (_syncCallback != null) {
                _syncCallback.invoke(false, "Not paired");
            }
            return;
        }
        var url = getServerUrl() + "/api/watch/cards?token=" + token;
        var options = {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        };
        Communications.makeWebRequest(url, null, options, method(:onSyncResponse));
    }

    function onSyncResponse(responseCode as Number, data as Dictionary or String or Null) as Void {
        if (responseCode == 200 && data instanceof Dictionary) {
            var dict = data as Dictionary;
            var paired = dict["paired"];
            var uid = dict["uid"];
            var cards = dict["cards"];
            var actions = dict["pending_actions"];
            var pro = dict["is_pro"];
            var ver = dict["version"];

            if (paired instanceof Boolean) {
                Storage.setValue(KEY_PAIRED, paired);
            }
            if (uid instanceof String) {
                var prevUid = getUid();
                if (prevUid != null && !prevUid.equals(uid as String)) {
                    // UID was rotated: force re-fetching pairing QR next time
                    Storage.deleteValue(KEY_PAIR_QR_SIZE);
                    Storage.deleteValue(KEY_PAIR_QR_BITS);
                }
                Storage.setValue(KEY_UID, uid);
            }
            if (pro instanceof Boolean) {
                Storage.setValue(KEY_IS_PRO, pro);
            }
            if (ver instanceof Number) {
                Storage.setValue(KEY_SYNC_VER, ver);
            }
            if (cards instanceof Array) {
                Storage.setValue(KEY_CARDS, cards);
            }
            if (actions instanceof Array) {
                Storage.setValue(KEY_PENDING_ACTIONS, actions);
            } else {
                Storage.deleteValue(KEY_PENDING_ACTIONS);
            }
            if (_syncCallback != null) {
                var msg = (paired instanceof Boolean && !(paired as Boolean)) ? "Scan QR" : "Synced";
                _syncCallback.invoke(true, msg);
            }
            return;
        }
        if (responseCode == 401) {
            resetPairing();
        }
        if (_syncCallback != null) {
            _syncCallback.invoke(false, "Sync err: " + responseCode.toString());
        }
    }

    function confirmAction(
        actionUid as String,
        decision as String,
        callback as Method(ok as Boolean, message as String) as Void
    ) as Void {
        _actionCallback = callback;
        var token = getDeviceToken();
        if (token == null) {
            if (_actionCallback != null) {
                _actionCallback.invoke(false, "Not paired");
            }
            return;
        }
        var url = getServerUrl() + "/api/watch/actions/" + actionUid + "/confirm?token=" + token;
        var params = {
            "decision" => decision
        };
        var options = {
            :method => Communications.HTTP_REQUEST_METHOD_POST,
            :headers => {
                "Content-Type" => Communications.REQUEST_CONTENT_TYPE_JSON
            },
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        };
        Communications.makeWebRequest(url, params, options, method(:onActionConfirmResponse));
    }

    function onActionConfirmResponse(responseCode as Number, data as Dictionary or String or Null) as Void {
        if (responseCode == 200 && data instanceof Dictionary) {
            var dict = data as Dictionary;
            var newUid = dict["new_uid"];
            if (newUid instanceof String) {
                Storage.setValue(KEY_UID, newUid);
                Storage.deleteValue(KEY_PAIR_QR_SIZE);
                Storage.deleteValue(KEY_PAIR_QR_BITS);
            }
            if (_actionCallback != null) {
                _actionCallback.invoke(true, "Done");
            }
            return;
        }
        if (_actionCallback != null) {
            _actionCallback.invoke(false, "Err: " + responseCode.toString());
        }
    }
}
