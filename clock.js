// Shows the visitor's local time and updates it every second.
// A classic script (not a module) so the page also works when opened from a folder.
(function () {
  var OPTIONS = { hour: "2-digit", minute: "2-digit", second: "2-digit" };

  // undefined locale = the visitor's browser language; time zone = the visitor's own.
  function formatTime(date) {
    return date.toLocaleTimeString(undefined, OPTIONS);
  }

  function render(el, date) {
    el.textContent = formatTime(date);
    el.setAttribute("datetime", date.toISOString());
  }

  function start(el, now, every) {
    now = now || function () { return new Date(); };
    every = every || setInterval;
    render(el, now());
    return every(function () { render(el, now()); }, 1000);
  }

  var api = { formatTime: formatTime, render: render, start: start };

  if (typeof module !== "undefined" && module.exports) {
    module.exports = api;
  } else {
    var el = document.getElementById("clock");
    if (el) start(el);
  }
})();
