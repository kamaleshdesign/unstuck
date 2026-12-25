// Runs inside the page, apart from the page's own scripts. Reads what is visible and performs one action at a time.
globalThis.__unstuck ??= (() => {
  const SELECTOR = "a[href],button,input,textarea,select,summary,[role=button],[role=link],[role=textbox],[role=searchbox],[role=checkbox],[role=radio],[role=combobox],[role=menuitem],[role=tab],[role=option],[role=switch],[contenteditable=''],[contenteditable=true]";
  const TEXT_PAGE = 6000;
  let items = new Map(), offset = 0, layer;

  const squash = (s, n) => (s ?? "").replace(/\s+/g, " ").trim().slice(0, n);
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

  function* all(root) {
    for (const el of root.querySelectorAll("*")) {
      if (el === layer?.host) continue;
      if (el.matches(SELECTOR)) yield el;
      if (el.shadowRoot) yield* all(el.shadowRoot);
    }
  }
  function visible(el) {
    if (!el.checkVisibility({ opacityProperty: true, visibilityProperty: true })) return false;
    const r = el.getBoundingClientRect();
    return r.width > 1 && r.height > 1 && r.right > 0 && r.left < innerWidth;
  }
  const editable = (el) => el.isContentEditable;
  function name(el) {
    const by = el.getAttribute("aria-labelledby")?.split(/\s+/).map((id) => el.getRootNode().getElementById?.(id)?.innerText).join(" ");
    const button = el.tagName === "INPUT" && /^(submit|button|reset)$/.test(el.type);
    const field = /^(INPUT|TEXTAREA|SELECT)$/.test(el.tagName) || editable(el);
    return squash(by || el.getAttribute("aria-label") || el.labels?.[0]?.innerText || (button && (el.value || el.type)) ||
      (!field && el.innerText) || el.placeholder || el.getAttribute("data-placeholder") || el.title || el.querySelector?.("img[alt]")?.alt || (field && el.name) || "", 100);
  }
  function role(el) {
    const r = el.getAttribute("role");
    if (r) return r;
    if (editable(el)) return "textbox";
    if (el.tagName === "A") return "link";
    if (el.tagName === "INPUT") return /^(submit|button|reset|image)$/.test(el.type) ? "button" : /^(checkbox|radio|file|date|time)$/.test(el.type) ? el.type : "textbox";
    return { TEXTAREA: "textbox", SELECT: "dropdown", SUMMARY: "button" }[el.tagName] ?? "button";
  }
  const isPrivate = (el) => el.type === "password" || /^(cc-|one-time-code|current-password|new-password)/.test(el.autocomplete ?? "") ||
    /\b(card ?number|cvv|cvc|otp|one.?time|passcode|password|pin code to pay|upi pin|aadhaar|pan number|account number)\b/i.test(name(el));
  const isSearch = (el) => el.type === "search" || role(el) === "searchbox" || !!el.closest("[role=search]") || /^(q|query|search)$/i.test(el.name ?? "") ;
  const submits = (el) => {
    const b = el.closest("button,input");
    if (!b?.form || !/^(submit|image)$/.test(b.type)) return false;
    return !(b.form.matches("[role=search]") || [...b.form.elements].some((f) => f !== b && isSearch(f)));
  };
  const value = (el) => isPrivate(el) ? "" : squash(editable(el) ? el.innerText : el.tagName === "SELECT" ? el.selectedOptions[0]?.text : /^(checkbox|radio|submit|button|file)$/.test(el.type) ? "" : el.value, 300);

  function look() {
    items = new Map();
    const found = [...all(document)].filter(visible).filter((el) => !(el.parentElement?.closest("a[href],button") && !el.matches("input,select,textarea")));
    const near = (el) => { const r = el.getBoundingClientRect(); return r.bottom > -200 && r.top < innerHeight + 400; };
    // Keep fields and nearby controls when a page has too many.
    const keep = new Set([...found.filter((e) => e.matches("input,textarea,select") || editable(e)), ...found.filter(near), ...found].slice(0, 160));
    const elements = found.filter((e) => keep.has(e)).map((el, i) => {
      items.set(i + 1, el);
      return {
        id: i + 1, role: role(el), name: name(el), value: value(el), private: isPrivate(el), search: isSearch(el), submits: submits(el),
        checked: el.checked === true || el.getAttribute("aria-checked") === "true", disabled: !!el.disabled, required: !!el.required && !el.value,
        options: el.tagName === "SELECT" ? [...el.options].slice(0, 30).map((o) => squash(o.text, 40)) : null,
      };
    });
    const text = (document.body?.innerText ?? "").replace(/[ \t]+/g, " ").replace(/\n{3,}/g, "\n\n");
    if (offset >= text.length) offset = 0;
    return {
      url: location.href, title: document.title, elements, text: text.slice(offset, offset + TEXT_PAGE), more: offset + TEXT_PAGE < text.length,
      links: found.filter((e) => e.tagName === "A").map((e) => e.href).slice(0, 400),
    };
  }

  /** What the person is about to send, for the approval card. */
  function contents(id) {
    const el = items.get(id);
    const box = el?.form ?? el?.closest("form,[role=dialog],[role=main],main,article") ?? document;
    return [...all(box)].filter((e) => visible(e) && (e.matches("input,textarea,select") || (editable(e) && !editable(e.parentElement ?? document.body))))
      .map((e) => ({ name: name(e), value: isPrivate(e) && e.value ? "hidden" : /^(checkbox|radio)$/.test(e.type) ? (e.checked ? "yes" : "") : editable(e) ? e.innerText.trim().slice(0, 1500) : /^(TEXTAREA)$/.test(e.tagName) ? e.value.slice(0, 1500) : value(e) }))
      .filter((f) => f.value).slice(0, 20);
  }

  function pointer() {
    if (layer?.host.isConnected) return layer;
    const host = document.createElement("div");
    host.style.cssText = "all:initial;position:fixed;inset:0;pointer-events:none;z-index:2147483647";
    const root = host.attachShadow({ mode: "closed" });
    root.innerHTML = `<style>
      #p{position:fixed;left:0;top:0;transition:transform .38s cubic-bezier(.3,.8,.3,1);filter:drop-shadow(0 2px 5px rgb(20 20 60/.35))}
      #r{position:fixed;border:3px solid #3a49f9;border-radius:10px;opacity:0;transition:opacity .15s}
      @media (prefers-reduced-motion:reduce){#p{transition:none}}</style>
      <div id="r"></div><svg id="p" width="30" height="34" viewBox="0 0 30 34"><path d="M3 2 27 19 16 20.5 10.5 31Z" fill="#3a49f9" stroke="#fff" stroke-width="2.5" stroke-linejoin="round"/></svg>`;
    document.documentElement.append(host);
    layer = { host, p: root.getElementById("p"), r: root.getElementById("r") };
    layer.p.style.transform = `translate(${innerWidth / 2}px,${innerHeight / 2}px)`;
    layer.p.getBoundingClientRect();
    return layer;
  }
  async function pointAt(el) {
    el.scrollIntoView({ block: "center", inline: "nearest", behavior: "instant" });
    const r = el.getBoundingClientRect(), { p, r: ring } = pointer();
    p.style.transform = `translate(${r.left + Math.min(r.width / 2, 120)}px,${r.top + r.height / 2}px)`;
    Object.assign(ring.style, { left: `${r.left - 5}px`, top: `${r.top - 5}px`, width: `${r.width + 4}px`, height: `${r.height + 4}px` });
    await sleep(400);
    ring.style.opacity = 1;
    setTimeout(() => (ring.style.opacity = 0), 600);
  }
  function press(el) {
    const r = el.getBoundingClientRect();
    const at = { bubbles: true, cancelable: true, composed: true, clientX: r.left + r.width / 2, clientY: r.top + r.height / 2, button: 0 };
    el.dispatchEvent(new PointerEvent("pointerdown", { ...at, pointerId: 1, isPrimary: true }));
    el.dispatchEvent(new MouseEvent("mousedown", at));
    el.focus?.({ preventScroll: true });
    el.dispatchEvent(new PointerEvent("pointerup", { ...at, pointerId: 1, isPrimary: true }));
    el.dispatchEvent(new MouseEvent("mouseup", at));
    el.click();
  }
  function setValue(el, v) {
    const proto = { INPUT: HTMLInputElement, TEXTAREA: HTMLTextAreaElement, SELECT: HTMLSelectElement }[el.tagName].prototype;
    Object.getOwnPropertyDescriptor(proto, "value").set.call(el, v); // Frameworks notice this, plain assignment they may not.
    el.dispatchEvent(new Event("input", { bubbles: true }));
    el.dispatchEvent(new Event("change", { bubbles: true }));
  }

  async function act(type, id, expected, text) {
    if (type === "scroll") {
      offset += TEXT_PAGE;
      scrollBy({ top: innerHeight * 0.8, behavior: "smooth" });
      return "ok";
    }
    const el = items.get(id);
    if (!el?.isConnected || !visible(el)) return "it is no longer on the page";
    if (name(el) !== expected) return "it changed since I looked";
    if (el.disabled) return "it is disabled";
    if (type !== "click" && isPrivate(el)) return "private field, the person must fill it in";
    await pointAt(el);
    if (type === "click") {
      if (el.tagName === "INPUT" && el.type === "file") return "the person must choose the file";
      press(el);
      return "ok";
    }
    if (type === "select") {
      if (el.tagName !== "SELECT") return "not a dropdown list, click it instead";
      const want = text.toLowerCase().trim();
      const o = [...el.options].find((x) => x.text.trim().toLowerCase() === want) ?? [...el.options].find((x) => x.text.toLowerCase().includes(want));
      if (!want || !o) return "no such option";
      setValue(el, o.value);
      return "ok";
    }
    if (type === "type") {
      el.focus();
      if (editable(el)) {
        const range = document.createRange();
        range.selectNodeContents(el);
        const sel = getSelection();
        sel.removeAllRanges(); sel.addRange(range);
        text.split("\n").forEach((part, i) => {
          if (i) document.execCommand("insertLineBreak");
          else if (!part) document.execCommand("delete");
          if (part) document.execCommand("insertText", false, part);
        });
        return squash(el.innerText, 40) === squash(text, 40) ? "ok" : "the text did not go in";
      }
      if (!el.matches("input,textarea") || /^(checkbox|radio|file|submit|button)$/.test(el.type)) return "not a text field";
      setValue(el, text);
      return el.value ? "ok" : "the field did not accept that text";
    }
    if (type === "press_enter") {
      el.focus();
      const key = { key: "Enter", code: "Enter", keyCode: 13, which: 13, bubbles: true, cancelable: true };
      const go = el.dispatchEvent(new KeyboardEvent("keydown", key));
      el.dispatchEvent(new KeyboardEvent("keyup", key));
      if (go && el.form && el.tagName === "INPUT") el.form.requestSubmit();
      return "ok";
    }
    return "unknown action";
  }

  /** Waits until the page stops changing, for up to 2 seconds. */
  const quiet = () => new Promise((done) => {
    let t = setTimeout(end, 300);
    const o = new MutationObserver(() => { clearTimeout(t); t = setTimeout(end, 300); });
    const cap = setTimeout(end, 2000);
    function end() { o.disconnect(); clearTimeout(t); clearTimeout(cap); done(); }
    o.observe(document, { childList: true, subtree: true, characterData: true });
  });
  const clear = () => { layer?.host.remove(); layer = null; };

  return { look, act, contents, quiet, clear };
})();
