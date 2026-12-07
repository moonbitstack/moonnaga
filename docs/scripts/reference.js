/* The reference: filter the catalogue, and keep the package index pointing at what is on screen. */

const search = document.getElementById("api-search-bar");
const empty = document.getElementById("spec-empty");
const packages = [...document.querySelectorAll(".spec-pkg")];

if (search) {
  search.addEventListener("input", () => {
    const needle = search.value.trim().toLowerCase();
    let shown = 0;
    for (const section of packages) {
      let visible = 0;
      for (const entry of section.querySelectorAll(".spec")) {
        const hit = !needle || entry.textContent.toLowerCase().includes(needle);
        entry.hidden = !hit;
        if (hit) visible += 1;
      }
      section.hidden = visible === 0;
      shown += visible;
    }
    if (empty) empty.hidden = shown > 0;
  });
}

if (packages.length && "IntersectionObserver" in window) {
  const links = new Map(
    [...document.querySelectorAll(".spec-index a")].map((link) => [link.getAttribute("href").slice(1), link])
  );
  const seen = new Map();
  const watcher = new IntersectionObserver(
    (entries) => {
      for (const entry of entries) seen.set(entry.target.id, entry.isIntersecting);
      const first = packages.find((section) => seen.get(section.id));
      links.forEach((link, id) => link.classList.toggle("is-current", Boolean(first && first.id === id)));
    },
    { rootMargin: "-20% 0px -55% 0px" }
  );
  packages.forEach((section) => watcher.observe(section));
}
