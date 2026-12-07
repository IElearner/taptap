// SPDX-License-Identifier: AGPL-3.0-only
mergeInto(LibraryManager.library, {
  MK_ReportProbe: function (payload) {
    var element = document.getElementById('authority-result');
    if (!element) {
      element = document.createElement('pre');
      element.id = 'authority-result';
      element.style.cssText = 'position:fixed;top:0;left:0;right:0;z-index:9999;background:white;color:black;padding:16px;white-space:pre-wrap';
      document.body.appendChild(element);
    }
    element.textContent = UTF8ToString(payload);
  }
});
