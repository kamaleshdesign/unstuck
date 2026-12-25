import type { ActionType, Control, El, Field, Page } from "./types";

type Editable = HTMLInputElement | HTMLTextAreaElement | HTMLSelectElement;
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
const squash = (s: string | null | undefined, n: number) => (s ?? "").replace(/\s+/g, " ").trim().slice(0, n);

/** Runs inside the desk frame. Lists its controls, moves the pointer and performs one action at a time. */
export function createControl(): Control {
  let items = new Map<number, HTMLElement>();
  let layer: { host: HTMLElement; pointer: SVGElement; ring: HTMLElement } | null = null;

  const isField = (el: Element): el is Editable => el.matches("input,textarea,select");
  const visible = (el: HTMLElement) => el.checkVisibility({ visibilityProperty: true, opacityProperty: true }) && el.getBoundingClientRect().width > 1;
  const name = (el: HTMLElement) => squash(el.getAttribute("aria-label") || (isField(el) && el.labels?.[0]?.innerText) || (!isField(el) && el.innerText) || (isField(el) ? el.name : ""), 100);
  const isPrivate = (el: HTMLElement) => el instanceof HTMLInputElement && el.type === "password";
  const valueOf = (el: HTMLElement) => (isField(el) && !isPrivate(el) ? el.value : "");
  const role = (el: HTMLElement) => el instanceof HTMLSelectElement ? "dropdown" : el instanceof HTMLInputElement && /^(date|time|number)$/.test(el.type) ? el.type : isField(el) ? "textbox" : "button";
  const all = () => [...document.querySelectorAll<HTMLElement>("button,input,textarea,select")].filter(visible);

  function look(): Page {
    items = new Map();
    const elements: El[] = all().map((el, i) => {
      items.set(i + 1, el);
      return {
        id: i + 1, role: role(el), name: name(el), value: valueOf(el).slice(0, 4000), private: isPrivate(el),
        submits: el instanceof HTMLButtonElement && el.type === "submit" && !!el.form,
        checked: el.getAttribute("aria-pressed") === "true", disabled: (el as HTMLButtonElement).disabled,
        options: el instanceof HTMLSelectElement ? [...el.options].map((o) => o.text) : null,
      };
    });
    return { title: document.body.dataset.tool ?? "", elements };
  }

  function contents(id: number): Field[] {
    const box = items.get(id)?.closest("section") ?? document;
    return [...box.querySelectorAll<Editable>("[data-out]")].map((e) => ({ name: name(e), value: e.value.slice(0, 1500) })).filter((f) => f.value).slice(0, 30);
  }

  function pointer() {
    if (layer?.host.isConnected) return layer;
    const host = document.createElement("div");
    host.setAttribute("aria-hidden", "true");
    host.style.cssText = "position:fixed;inset:0;pointer-events:none;z-index:99";
    const root = host.attachShadow({ mode: "open" });
    root.innerHTML = `<style>#p{position:fixed;left:0;top:0;transition:transform .3s cubic-bezier(.3,.8,.3,1);filter:drop-shadow(0 3px 6px rgb(33 33 145/.35))}
      #r{position:fixed;border:2.5px solid #ee7944;border-radius:14px;opacity:0;transition:opacity .15s}
      @media (prefers-reduced-motion:reduce){#p{transition:none}}</style><div id="r"></div>
      <svg id="p" width="30" height="34" viewBox="0 0 30 34"><path d="M3 2 27 19 16 20.5 10.5 31Z" fill="#ee7944" stroke="#fff" stroke-width="2.5" stroke-linejoin="round"/></svg>`;
    document.body.append(host);
    layer = { host, pointer: root.querySelector("svg")!, ring: root.querySelector<HTMLElement>("#r")! };
    layer.pointer.style.transform = `translate(${innerWidth / 2}px,${innerHeight / 2}px)`;
    layer.pointer.getBoundingClientRect();
    return layer;
  }

  async function pointAt(el: HTMLElement) {
    // Scrolls only the desk. scrollIntoView would also move the page around the frame.
    const box = document.scrollingElement!, at = el.getBoundingClientRect();
    // The bottom padding of the desk is the part hidden behind the voice bar.
    const room = innerHeight - parseFloat(getComputedStyle(document.querySelector(".desk")!).paddingBottom);
    if (at.top < 16 || at.bottom > room) box.scrollTop += at.top - room / 2 + Math.min(at.height, room * 0.6) / 2;
    const r = el.getBoundingClientRect(), l = pointer();
    l.pointer.style.transform = `translate(${r.left + Math.min(r.width / 2, 110)}px,${r.top + Math.min(r.height / 2, 60)}px)`;
    Object.assign(l.ring.style, { left: `${r.left - 4}px`, top: `${r.top - 4}px`, width: `${r.width + 3}px`, height: `${r.height + 3}px`, opacity: "1" });
    await sleep(320);
  }

  function setValue(el: Editable, v: string) {
    const proto = el instanceof HTMLInputElement ? HTMLInputElement : el instanceof HTMLTextAreaElement ? HTMLTextAreaElement : HTMLSelectElement;
    Object.getOwnPropertyDescriptor(proto.prototype, "value")!.set!.call(el, v); // React notices this, a plain assignment it does not.
    el.dispatchEvent(new Event(el instanceof HTMLSelectElement ? "change" : "input", { bubbles: true }));
  }

  async function act(type: ActionType, id: number | null, expected: string, text: string) {
    const el = items.get(id ?? 0);
    if (!el?.isConnected || !visible(el)) return "it is no longer there";
    if (name(el) !== expected) return "it changed since I looked";
    if ((el as HTMLButtonElement).disabled) return "it is disabled";
    if (isPrivate(el)) return "private field";
    await pointAt(el);
    if (type === "click") { el.click(); return "ok"; }
    if (!isField(el)) return "not a field";
    if (type === "select") {
      const o = el instanceof HTMLSelectElement && [...el.options].find((x) => x.text.toLowerCase() === text.trim().toLowerCase());
      if (!o) return "no such option";
      setValue(el, o.value);
      return "ok";
    }
    if (el instanceof HTMLSelectElement) return "use select for this";
    const still = matchMedia("(prefers-reduced-motion: reduce)").matches;
    if (el instanceof HTMLTextAreaElement && !still) {
      // Long text is written out so the person can follow along.
      const chunk = Math.max(2, Math.ceil(text.length / 45));
      for (let i = chunk; i < text.length; i += chunk) { setValue(el, text.slice(0, i)); await sleep(16); }
    }
    setValue(el, text);
    return el.value || !text ? "ok" : `that text does not fit a ${role(el)} field`;
  }

  return { look, act, contents, clear() {
    layer?.host.remove(); layer = null;
    // Finish with the result's buttons in view, not behind the voice bar.
    const acts = document.querySelector(".acts"), desk = document.querySelector(".desk");
    if (!acts || !desk) return;
    const under = acts.getBoundingClientRect().bottom + 16 - (innerHeight - parseFloat(getComputedStyle(desk).paddingBottom));
    if (under > 0) document.scrollingElement!.scrollBy({ top: under, behavior: "smooth" });
  } };
}
