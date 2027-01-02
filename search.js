document.addEventListener("DOMContentLoaded", async () => {
  const input = document.getElementById("api-search");
  if (!input) return;
  const status = document.getElementById("search-status");
  const results = document.getElementById("search-results");
  const focusIfRequested = () => {
    if (window.location.hash === "#search") input.focus();
  };
  const params = new URLSearchParams(window.location.search);
  const initialQuery = params.get("q");
  if (initialQuery && !input.value) input.value = initialQuery;
  window.addEventListener("hashchange", focusIfRequested);
  focusIfRequested();
  try {
    const response = await fetch("search-index.json");
    if (!response.ok) throw new Error("Search index unavailable");
    const rawIndex = await response.json();
    const index = rawIndex.map(item => {
      const lower = item.label.toLowerCase();
      const clean = lower.replace(/\.(dm|md)$/, "");
      const tail = clean.split("/").pop() || clean;
      return { label: item.label, url: item.url, lower, clean, tail };
    });
    const rankMatch = (item, words, joined) => {
      if (item.clean === joined || item.lower === joined) return 0;
      if (item.tail === joined) return 1;
      if (item.clean.startsWith(joined)) return 2;
      if (item.tail.startsWith(words[0])) return 3;
      return 4;
    };
    const search = () => {
      const words = input.value.trim().toLowerCase().split(/\s+/).map(word => word.replace(/^\/+/, "")).filter(Boolean);
      results.replaceChildren();
      if (!words.length) {
        status.textContent = "Search " + index.length + " documented pages and members. Coverage is incremental.";
        return;
      }
      const joined = words.join("/");
      const matches = index.filter(item => words.every(word => item.lower.includes(word)));
      matches.sort((a, b) => {
        const ra = rankMatch(a, words, joined);
        const rb = rankMatch(b, words, joined);
        if (ra !== rb) return ra - rb;
        if (a.label.length !== b.label.length) return a.label.length - b.label.length;
        return a.label.localeCompare(b.label);
      });
      status.textContent = matches.length + " results" + (matches.length > 100 ? " (first 100 shown; refine your search)" : "");
      for (const item of matches.slice(0, 100)) {
        const li = document.createElement("li");
        const link = document.createElement("a");
        link.href = item.url;
        link.textContent = item.label;
        li.append(link);
        results.append(li);
      }
    };
    input.addEventListener("input", search);
    input.addEventListener("keydown", event => {
      if (event.key === "Enter") {
        const first = results.querySelector("a");
        if (first) first.focus();
      } else if (event.key === "Escape" && input.value) {
        input.value = "";
        search();
      }
    });
    search();
  } catch (error) {
    status.textContent = "Search could not load. Browse the module and type trees below.";
  }
});
