/* The cornice: four-state theme, language, the scroll trace, and the rules that keep
   the painted surfaces from being dragged or selected by accident. */

(() => {
  const THEME_KEY = "moonnaga_theme";
  const TZ_KEY = "moonnaga_tz";
  const LANG_KEY = "moonnaga_lang";
  const root = document.documentElement;

  const store = {
    get(key) {
      try {
        return sessionStorage.getItem(key);
      } catch (_) {
        return null;
      }
    },
    set(key, value) {
      try {
        sessionStorage.setItem(key, value);
      } catch (_) {}
    },
  };

  /* --- light and shadow --- */

  function localZone() {
    try {
      return Intl.DateTimeFormat().resolvedOptions().timeZone || "UTC";
    } catch (_) {
      return "UTC";
    }
  }

  function hourIn(zone) {
    try {
      const parts = new Intl.DateTimeFormat("en-GB", {
        hour: "numeric",
        hour12: false,
        timeZone: zone,
      }).formatToParts(new Date());
      const hour = parts.find((part) => part.type === "hour");
      return hour ? Number(hour.value) % 24 : new Date().getHours();
    } catch (_) {
      return new Date().getHours();
    }
  }

  function resolve(mode, zone) {
    if (mode === "light" || mode === "dark") return mode;
    if (mode === "scheduled") {
      const hour = hourIn(zone);
      return hour >= 7 && hour < 19 ? "light" : "dark";
    }
    return window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light";
  }

  const LABELS = {
    en: { system: "Auto", light: "Daylight", dark: "Nocturne", scheduled: "Timed" },
    zh: { system: "随系统", light: "晴昼", dark: "群青夜", scheduled: "定时" },
  };

  function applyTheme(mode, persist) {
    if (persist) store.set(THEME_KEY, mode);
    const zone = store.get(TZ_KEY) || localZone();
    root.dataset.themeMode = mode;
    root.dataset.resolvedTheme = resolve(mode, zone);
    document.querySelectorAll("[data-theme-opt]").forEach((button) => {
      button.setAttribute("aria-pressed", button.dataset.themeOpt === mode ? "true" : "false");
    });
    const label = document.getElementById("theme-label");
    if (label) {
      const lang = root.dataset.lang === "zh" ? "zh" : "en";
      label.textContent = LABELS[lang][mode] || LABELS[lang].system;
    }
  }

  /* --- language --- */

  function detectLang() {
    const saved = store.get(LANG_KEY);
    if (saved === "zh" || saved === "en") return saved;
    const primary = String((navigator.languages && navigator.languages[0]) || navigator.language || "").toLowerCase();
    if (primary.startsWith("zh")) return "zh";
    return "en";
  }

  function applyLang(lang, persist) {
    if (persist) store.set(LANG_KEY, lang);
    root.dataset.lang = lang;
    root.lang = lang === "zh" ? "zh-CN" : "en";
    document.querySelectorAll("[data-en][data-zh]").forEach((node) => {
      node.textContent = lang === "zh" ? node.dataset.zh : node.dataset.en;
    });
    document.querySelectorAll("[data-placeholder-en][data-placeholder-zh]").forEach((node) => {
      node.setAttribute("placeholder", lang === "zh" ? node.dataset.placeholderZh : node.dataset.placeholderEn);
    });
    const toggle = document.getElementById("lang-toggle");
    if (toggle) toggle.textContent = lang === "zh" ? "EN" : "中文";
    applyTheme(root.dataset.themeMode || "system", false);
  }

  const params = new URLSearchParams(window.location.search);
  const initialMode = params.get("theme") || store.get(THEME_KEY) || "system";
  const initialLang = params.get("lang") || detectLang();
  root.dataset.themeMode = initialMode;
  root.dataset.resolvedTheme = resolve(initialMode, store.get(TZ_KEY) || localZone());
  root.dataset.lang = initialLang;
  root.lang = initialLang === "zh" ? "zh-CN" : "en";

  /* --- the scroll trace --- */

  function paintScroll() {
    const doc = document.documentElement;
    root.classList.toggle("at-top", window.scrollY === 0);
    const span = doc.scrollHeight - window.innerHeight;
    const progress = span > 0 ? Math.min(1, Math.max(0, window.scrollY / span)) : 0;
    const trace = document.querySelector(".cornice-trace i");
    if (trace) trace.style.transform = `scaleX(${progress.toFixed(4)})`;
  }

  let pending = false;
  window.addEventListener(
    "scroll",
    () => {
      if (pending) return;
      pending = true;
      requestAnimationFrame(() => {
        pending = false;
        paintScroll();
      });
    },
    { passive: true }
  );
  window.addEventListener("resize", paintScroll, { passive: true });

  /* --- start --- */

  document.addEventListener("DOMContentLoaded", () => {
    const zoneSelect = document.getElementById("tz-box");
    if (zoneSelect) {
      const current = store.get(TZ_KEY) || localZone();
      const zones = [current, "UTC", "Asia/Shanghai", "Asia/Tokyo", "Europe/London", "America/New_York"].filter(
        (zone, index, all) => zone && all.indexOf(zone) === index
      );
      zoneSelect.innerHTML = zones.map((zone) => `<option value="${zone}">${zone}</option>`).join("");
      zoneSelect.value = current;
      zoneSelect.addEventListener("change", () => {
        store.set(TZ_KEY, zoneSelect.value);
        applyTheme(root.dataset.themeMode || "system", false);
      });
    }

    const trigger = document.getElementById("palette-trigger");
    const palette = document.getElementById("palette");
    if (trigger && palette) {
      const close = () => {
        palette.hidden = true;
        trigger.setAttribute("aria-expanded", "false");
      };
      trigger.addEventListener("click", (event) => {
        event.stopPropagation();
        const open = palette.hidden;
        palette.hidden = !open;
        trigger.setAttribute("aria-expanded", open ? "true" : "false");
      });
      document.addEventListener("click", (event) => {
        if (!palette.contains(event.target) && event.target !== trigger) close();
      });
      document.addEventListener("keydown", (event) => {
        if (event.key === "Escape") close();
      });
    }

    document.querySelectorAll("[data-theme-opt]").forEach((button) => {
      button.addEventListener("click", () => applyTheme(button.dataset.themeOpt, true));
    });

    const langToggle = document.getElementById("lang-toggle");
    if (langToggle) {
      langToggle.addEventListener("click", () => applyLang(root.dataset.lang === "zh" ? "en" : "zh", true));
    }

    if (window.matchMedia) {
      const query = window.matchMedia("(prefers-color-scheme: dark)");
      const follow = () => {
        if ((root.dataset.themeMode || "system") === "system") applyTheme("system", false);
      };
      if (query.addEventListener) query.addEventListener("change", follow);
    }

    document.querySelectorAll("[data-copy]").forEach((button) => {
      button.addEventListener("click", async () => {
        const target = document.querySelector(button.dataset.copy);
        if (!target) return;
        const written = button.textContent;
        try {
          await navigator.clipboard.writeText(target.textContent.trim());
          button.textContent = root.dataset.lang === "zh" ? "已复制" : "Copied";
        } catch (_) {
          button.textContent = root.dataset.lang === "zh" ? "手动复制" : "Select it";
        }
        window.setTimeout(() => {
          button.textContent = written;
        }, 1400);
      });
    });

    /* the catalogue rail: which movement is level with the eye, and how dark the wall is there */
    const rail = document.querySelector(".movements");
    if (rail && "IntersectionObserver" in window) {
      const links = [...rail.querySelectorAll(".movement")];
      const sections = links
        .map((link) => document.querySelector(link.getAttribute("href")))
        .filter(Boolean);
      const seen = new Map();
      const watcher = new IntersectionObserver(
        (entries) => {
          for (const entry of entries) seen.set(entry.target.id, entry.isIntersecting ? entry.intersectionRatio : 0);
          let best = null;
          let ratio = 0;
          for (const section of sections) {
            const value = seen.get(section.id) || 0;
            if (value > ratio) { ratio = value; best = section; }
          }
          if (!best) return;
          rail.dataset.tone = best.dataset.tone || "dark";
          for (const link of links) {
            link.classList.toggle("is-here", link.getAttribute("href") === "#" + best.id);
          }
        },
        { rootMargin: "-45% 0px -45% 0px", threshold: [0, 0.01, 0.25, 0.6, 1] }
      );
      sections.forEach((section) => watcher.observe(section));
    }

    applyLang(initialLang, false);
    applyTheme(initialMode, false);
    paintScroll();
  });

  /* --- the painted surfaces: no ghost-drag, no page-wide selection --- */

  document.addEventListener("dragstart", (event) => {
    if (!(event.target && event.target.closest && event.target.closest("[draggable='true']"))) {
      event.preventDefault();
    }
  });

  document.addEventListener("keydown", (event) => {
    const isSelectAll = (event.ctrlKey || event.metaKey) && !event.altKey && !event.shiftKey && String(event.key).toLowerCase() === "a";
    if (!isSelectAll) return;
    const target = event.target;
    if (target && (target.tagName === "INPUT" || target.tagName === "TEXTAREA" || target.isContentEditable)) return;
    const selection = window.getSelection && window.getSelection();
    const anchor = selection && selection.anchorNode
      ? selection.anchorNode.nodeType === 1
        ? selection.anchorNode
        : selection.anchorNode.parentElement
      : null;
    const block = anchor && anchor.closest ? anchor.closest("pre, [data-selectable]") : null;
    if (block && selection && !selection.isCollapsed) {
      event.preventDefault();
      const range = document.createRange();
      range.selectNodeContents(block);
      selection.removeAllRanges();
      selection.addRange(range);
      return;
    }
    event.preventDefault();
  });
})();
