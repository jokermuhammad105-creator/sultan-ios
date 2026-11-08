package com.kingdev.sultan

/**
 * The store website asks the browser for web-push (Notification + firebase.messaging().getToken()).
 * Android WebView has no web push, so this script, injected before the page runs, routes those
 * calls to the app's native Firebase Cloud Messaging token. The site then saves that token as it
 * would a web token, and the push server reaches the phone through native FCM.
 */
object PushShim {
    val JS = """
(function () {
  if (window.__sultanShim) return; window.__sultanShim = 1;
  var N = window.SultanNative; if (!N) return;
  var waiting = [];
  function NotifShim() {}
  NotifShim.permission = N.permission();
  NotifShim.requestPermission = function (cb) {
    return new Promise(function (res) {
      if (NotifShim.permission === 'granted') { res('granted'); if (cb) cb('granted'); return; }
      waiting.push(function (p) { res(p); if (cb) cb(p); });
      N.requestPermission();
    });
  };
  window.__sultanPerm = function (p) {
    NotifShim.permission = p;
    waiting.splice(0).forEach(function (f) { f(p); });
  };
  try { Object.defineProperty(window, 'Notification', { value: NotifShim, configurable: true, writable: true }); }
  catch (e) { window.Notification = NotifShim; }

  function nativeToken() {
    return new Promise(function (res) {
      var n = 0;
      (function tryGet() {
        var t = N.getToken();
        if (t || n++ > 40) res(t || null); else setTimeout(tryGet, 250);
      })();
    });
  }
  function messagingShim() {
    return {
      getToken: function () { return nativeToken(); },
      deleteToken: function () { return Promise.resolve(true); },
      onMessage: function () { return function () {}; },
      onTokenRefresh: function () {},
      useServiceWorker: function () {},
      usePublicVapidKey: function () {}
    };
  }
  messagingShim.isSupported = function () { return true; };

  function patch(fb) {
    if (!fb || fb.__sultanPatched) return;
    if (!fb.messaging) return false;
    try { Object.defineProperty(fb, 'messaging', { value: messagingShim, configurable: true, writable: true }); }
    catch (e) { fb.messaging = messagingShim; }
    fb.__sultanPatched = true;
    return true;
  }
  var fbRef;
  function watch(fb) {
    if (!fb) return;
    if (patch(fb)) return;
    var tries = 0;
    var iv = setInterval(function () { if (patch(fb) || ++tries > 400) clearInterval(iv); }, 25);
    document.addEventListener('DOMContentLoaded', function () { patch(fb); });
  }
  try {
    Object.defineProperty(window, 'firebase', {
      configurable: true,
      get: function () { return fbRef; },
      set: function (v) { fbRef = v; watch(v); }
    });
  } catch (e) {}

  if (!('serviceWorker' in navigator)) {
    var reg = { pushManager: null, showNotification: function () { return Promise.resolve(); } };
    try {
      Object.defineProperty(navigator, 'serviceWorker', { value: {
        register: function () { return Promise.resolve(reg); },
        ready: Promise.resolve(reg),
        getRegistrations: function () { return Promise.resolve([reg]); },
        addEventListener: function () {}
      }, configurable: true });
    } catch (e) {}
  }
})();
""".trimIndent()
}
