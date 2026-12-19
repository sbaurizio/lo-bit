// Lo-Bit website: theme switcher (remembered across pages) and copy buttons.
(function () {
  "use strict";
  var KEY = "lobit-site-theme";
  var root = document.documentElement;

  function apply(theme) {
    root.setAttribute("data-theme", theme);
    document.querySelectorAll("[data-theme-set]").forEach(function (b) {
      b.setAttribute("aria-pressed", String(b.dataset.themeSet === theme));
    });
  }

  var saved = null;
  try { saved = localStorage.getItem(KEY); } catch (e) { /* storage blocked */ }
  apply(saved || "holographic-night");

  // Screenshot zoom: one shared overlay, closed by a click anywhere or Escape.
  var box = null;
  function openLightbox(img) {
    if (!box) {
      box = document.createElement("div");
      box.className = "lightbox";
      box.setAttribute("role", "dialog");
      box.setAttribute("aria-modal", "true");
      box.innerHTML = '<button type="button" class="close">Close</button><img alt="">';
      document.body.appendChild(box);
    }
    var big = box.querySelector("img");
    big.src = img.dataset.full || img.src;
    big.alt = img.alt;
    box.classList.add("open");
    box.querySelector(".close").focus();
  }
  function closeLightbox() { if (box) box.classList.remove("open"); }
  document.addEventListener("keydown", function (event) {
    if (event.key === "Escape") closeLightbox();
  });

  document.addEventListener("click", function (event) {
    var themeButton = event.target.closest("[data-theme-set]");
    if (themeButton) {
      var theme = themeButton.dataset.themeSet;
      apply(theme);
      try { localStorage.setItem(KEY, theme); } catch (e) { /* storage blocked */ }
      return;
    }
    var shot = event.target.closest(".phone .screen img");
    if (shot) { openLightbox(shot); return; }
    if (event.target.closest(".lightbox")) { closeLightbox(); return; }
    var copyButton = event.target.closest("[data-copy]");
    if (copyButton) {
      var text = document.getElementById(copyButton.dataset.copy).textContent;
      navigator.clipboard.writeText(text).then(function () {
        var label = copyButton.textContent;
        copyButton.textContent = "Copied";
        setTimeout(function () { copyButton.textContent = label; }, 1400);
      });
    }
  });
})();
