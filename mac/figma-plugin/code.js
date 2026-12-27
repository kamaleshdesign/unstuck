// Made by scripts/plugin.mjs from code.ts. Do not edit.
// Draws what the Unstuck app asks for, from a fixed list of operations and node types.
// Nothing sent here is ever run as code.
// Figma's sandbox is picky: no optional chaining, nullish coalescing or object spread here.
// Edit this file, then run: node scripts/plugin.mjs

// --- drawing ---
const INK = "#1d1d2f";

function rgb(hex        )      {
  const n = parseInt(String(hex).replace("#", ""), 16);
  return { r: ((n >> 16) & 255) / 255, g: ((n >> 8) & 255) / 255, b: (n & 255) / 255 };
}

function hex(color     )         {
  const part = (v        ) => ("0" + Math.round(v * 255).toString(16)).slice(-2);
  return "#" + part(color.r) + part(color.g) + part(color.b);
}

function paints(color        , color2        )        {
  if (!color) return [];
  if (!color2) return [{ type: "SOLID", color: rgb(color) }];
  const stop = (c        , position        ) => {
    const v = rgb(c);
    return { position: position, color: { r: v.r, g: v.g, b: v.b, a: 1 } };
  };
  // Top to bottom.
  return [{ type: "GRADIENT_LINEAR", gradientTransform: [[0, 1, 0], [-1, 0, 1]], gradientStops: [stop(color, 0), stop(color2, 1)] }];
}

// The asked font if this Mac has it, else Inter.
async function font(family        , weight        )               {
  const style = weight || "Regular";
  const tries = [
    { family: family || "Inter", style: style },
    { family: family || "Inter", style: style.replace(" ", "") },
    { family: family || "Inter", style: "Regular" },
    { family: "Inter", style: style },
    { family: "Inter", style: "Regular" }
  ];
  for (const name of tries) {
    try {
      await figma.loadFontAsync(name);
      return name;
    } catch (error) {}
  }
  throw new Error("No font could be loaded.");
}

async function styleIds()               {
  const found      = {};
  for (const style of await figma.getLocalPaintStylesAsync()) {
    const paint      = style.paints[0];
    if (paint && paint.type === "SOLID") found[hex(paint.color)] = style.id;
  }
  return found;
}

async function colour(node     , spec     , styles     ) {
  node.fills = paints(spec.color, spec.color2);
  const id = spec.color && !spec.color2 ? styles[String(spec.color).toLowerCase()] : null;
  if (id) await node.setFillStyleIdAsync(id);
}

function alignment(value        )         {
  if (value === "center") return "CENTER";
  if (value === "end") return "MAX";
  if (value === "space_between") return "SPACE_BETWEEN";
  return "MIN";
}

async function make(spec     , images     , styles     )               {
  let node     ;
  if (spec.type === "frame") {
    node = figma.createFrame();
    node.layoutMode = spec.direction === "horizontal" ? "HORIZONTAL" : "VERTICAL";
    node.paddingTop = node.paddingBottom = node.paddingLeft = node.paddingRight = spec.padding || 0;
    node.itemSpacing = spec.gap || 0;
    node.primaryAxisAlignItems = alignment(spec.justify);
    node.counterAxisAlignItems = spec.align === "space_between" ? "MIN" : alignment(spec.align);
    node.clipsContent = true;
    await colour(node, spec, styles);
  } else if (spec.type === "text") {
    node = figma.createText();
    node.fontName = await font(spec.font, spec.weight);
    node.characters = spec.text || "";
    node.fontSize = spec.size || 32;
    node.textAlignHorizontal = spec.align === "center" ? "CENTER" : spec.align === "end" ? "RIGHT" : "LEFT";
    await colour(node, { color: spec.color || INK, color2: spec.color2 }, styles);
  } else if (spec.type === "ellipse") {
    node = figma.createEllipse();
    await colour(node, spec, styles);
  } else if (spec.type === "line") {
    node = figma.createLine();
    node.strokes = paints(spec.color || INK, "");
    node.strokeWeight = spec.height || 4;
  } else {
    node = figma.createRectangle();
    await colour(node, spec, styles);
    if (spec.type === "image" && images[spec.image]) {
      const picture = figma.createImage(figma.base64Decode(images[spec.image]));
      node.fills = [{ type: "IMAGE", imageHash: picture.hash, scaleMode: "FILL" }];
    }
  }
  node.name = spec.name || spec.type;
  if (spec.stroke && spec.type !== "line" && spec.type !== "text") {
    node.strokes = paints(spec.stroke, "");
    node.strokeWeight = 2;
  }
  if (spec.radius && "cornerRadius" in node && spec.type !== "ellipse") node.cornerRadius = spec.radius;
  if (spec.shadow) {
    node.effects = [{ type: "DROP_SHADOW", color: { r: 0, g: 0, b: 0, a: 0.18 }, offset: { x: 0, y: 12 }, radius: 32, spread: 0, visible: true, blendMode: "NORMAL" }];
  }
  return node;
}

// Sizes a node once it is inside its parent. A null width fills; a null height fits.
function size(node     , spec     ) {
  const floating = spec.x !== null && spec.x !== undefined && spec.y !== null && spec.y !== undefined;
  if (spec.type === "text") {
    node.textAutoResize = "HEIGHT";
    if (spec.width) node.resize(spec.width, node.height);
    else node.layoutSizingHorizontal = "FILL";
    return;
  }
  if (floating) {
    node.layoutPositioning = "ABSOLUTE";
    node.resize(spec.width || 200, spec.type === "line" ? 0 : spec.height || 200);
    node.x = spec.x;
    node.y = spec.y;
    return;
  }
  const height = spec.type === "line" ? 0 : spec.height || (spec.type === "frame" ? 100 : 120);
  node.resize(spec.width || 100, height);
  if (!spec.width) node.layoutSizingHorizontal = "FILL";
  else if (spec.type === "frame") node.layoutSizingHorizontal = "FIXED";
  if (spec.type === "frame") node.layoutSizingVertical = spec.height ? "FIXED" : "HUG";
}

function everyNode(node     )        {
  let all = [node];
  if (node.children) for (const child of node.children) all = all.concat(everyNode(child));
  return all;
}

// The height the content really wants.
function wanted(root     )         {
  root.layoutSizingVertical = "HUG";
  const height = root.height;
  root.layoutSizingVertical = "FIXED";
  return height;
}

// Shrinks type and spacing until everything is inside the frame.
async function fit(root     , height        )                   {
  for (let round = 0; round < 8; round++) {
    if (wanted(root) <= height + 1) {
      root.resize(root.width, height);
      return true;
    }
    for (const node of everyNode(root)) {
      if (node.type === "TEXT") {
        await figma.loadFontAsync(node.fontName);
        node.fontSize = Math.max(12, Math.round(node.fontSize * 0.9));
      } else if (node.layoutMode && node.layoutMode !== "NONE") {
        node.itemSpacing = Math.round(node.itemSpacing * 0.85);
        node.paddingTop = node.paddingBottom = Math.round(node.paddingTop * 0.85);
      }
    }
  }
  root.resize(root.width, height);
  return false;
}

// Decoration stays clear of the words: it is pushed out towards its corner, and dropped if it cannot be.
function clearOfText(root     ) {
  // Where the letters really are, not the full width of their box.
  const box = (n     ) => n.absoluteRenderBounds || n.absoluteBoundingBox;
  const texts = everyNode(root).filter((n     ) => n.type === "TEXT").map(box);
  const hits = (a     ) => texts.some((b     ) => a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.height && b.y < a.y + a.height);
  for (const shape of everyNode(root).filter((n     ) => n.layoutPositioning === "ABSOLUTE")) {
    const right = shape.x + shape.width / 2 > shape.parent.width / 2;
    const down = shape.y + shape.height / 2 > shape.parent.height / 2;
    for (let step = 0; step < 12 && hits(box(shape)); step++) {
      shape.x += (right ? 1 : -1) * shape.width * 0.06;
      shape.y += (down ? 1 : -1) * shape.height * 0.06;
      shape.resize(shape.width * 0.94, shape.height * 0.94);
    }
    if (hits(box(shape))) shape.remove();
  }
}

async function draw(job     )               {
  const styles = await styleIds();
  const page = figma.currentPage;
  let left = 0;
  let top = 0;
  const others = page.children.filter((n     ) => n.id !== job.replace);
  if (others.length) {
    left = Math.max.apply(null, others.map((n     ) => n.x + n.width)) + 120;
    top = Math.min.apply(null, others.map((n     ) => n.y));
  }
  const made      = {};
  let root      = null;
  try {
    for (const spec of job.nodes) {
      const node = await make(spec, job.images || {}, styles);
      if (!root) {
        root = node;
        root.resize(job.width, job.height);
        root.layoutSizingHorizontal = "FIXED";
        root.layoutSizingVertical = "FIXED";
        if (!spec.color) root.fills = paints("#ffffff", "");
      } else {
        const parent = made[spec.parent] || root;
        parent.appendChild(node);
        size(node, spec);
      }
      made[spec.id] = node;
    }
    const fitted = await fit(root, job.height);
    clearOfText(root);
    root.setPluginData("unstuck", "1");
    // Only a frame Unstuck made a moment ago is ever replaced.
    const old      = job.replace ? await figma.getNodeByIdAsync(job.replace) : null;
    if (old && old.getPluginData("unstuck") === "1") {
      root.x = old.x;
      root.y = old.y;
      old.remove();
    } else {
      root.x = left;
      root.y = top;
    }
    page.selection = [root];
    figma.viewport.scrollAndZoomIntoView([root]);
    return { id: root.id, fitted: fitted };
  } catch (error) {
    if (root) root.remove();
    throw error;
  }
}

// What a change applies to: the selection, else the last frame Unstuck made.
function scope()        {
  const page = figma.currentPage;
  if (page.selection.length) return page.selection.slice(0, 4);
  const ours = page.children.filter((n     ) => n.getPluginData("unstuck") === "1");
  return ours.length ? [ours[ours.length - 1]] : [];
}

async function read()               {
  const out        = [];
  for (const top of scope()) {
    for (const node of everyNode(top).slice(0, 80)) {
      const entry      = { id: node.id, type: node.type.toLowerCase(), name: node.name, width: Math.round(node.width), height: Math.round(node.height) };
      if (node.type === "TEXT") {
        entry.text = node.characters.slice(0, 200);
        if (typeof node.fontSize === "number") entry.size = node.fontSize;
        if (node.fontName.family) entry.font = node.fontName.family + " " + node.fontName.style;
      }
      const fill = node.fills && node.fills.length ? node.fills[0] : null;
      if (fill && fill.type === "SOLID") entry.color = hex(fill.color);
      if (fill && fill.type === "GRADIENT_LINEAR") entry.color = hex(fill.gradientStops[0].color) + " to " + hex(fill.gradientStops[1].color);
      out.push(entry);
    }
  }
  return { nodes: out };
}

async function update(job     )               {
  const allowed      = {};
  for (const top of scope()) for (const node of everyNode(top)) allowed[node.id] = node;
  const styles = await styleIds();
  let changed = 0;
  for (const change of job.changes) {
    const node = allowed[change.id];
    if (!node) continue;
    if (node.type === "TEXT") {
      const current = typeof node.fontName === "symbol" ? { family: "Inter", style: "Regular" } : node.fontName;
      await figma.loadFontAsync(current);
      if (change.font || change.weight) node.fontName = await font(change.font || current.family, change.weight || current.style);
      if (change.text) node.characters = change.text;
      if (change.size) node.fontSize = change.size;
    }
    if (change.color) await colour(node, change, styles);
    if ((change.width || change.height) && node.resize) node.resize(change.width || node.width, change.height || node.height);
    if (change.radius !== null && change.radius !== undefined && "cornerRadius" in node) node.cornerRadius = change.radius;
    if (node.layoutMode && node.layoutMode !== "NONE") {
      if (change.gap !== null && change.gap !== undefined) node.itemSpacing = change.gap;
      if (change.padding !== null && change.padding !== undefined) node.paddingTop = node.paddingBottom = node.paddingLeft = node.paddingRight = change.padding;
    }
    changed++;
  }
  return { changed: changed };
}

async function picture(job     )               {
  const node      = await figma.getNodeByIdAsync(job.node);
  if (!node) throw new Error("That frame is gone.");
  const bytes = await node.exportAsync({ format: "PNG", constraint: { type: "WIDTH", value: 720 } });
  return { png: figma.base64Encode(bytes) };
}

async function perform(job     )               {
  if (job.op === "status") {
    const styles = await figma.getLocalPaintStylesAsync();
    const colours           = [];
    for (const style of styles) {
      const paint      = style.paints[0];
      if (paint && paint.type === "SOLID") colours.push(style.name + " " + hex(paint.color));
    }
    return { file: figma.root.name, page: figma.currentPage.name, selected: figma.currentPage.selection.map((n     ) => n.name).slice(0, 8), made: scope().length > 0, colours: colours.slice(0, 20) };
  }
  if (job.op === "draw") return draw(job);
  if (job.op === "read") return read();
  if (job.op === "update") return update(job);
  if (job.op === "picture") return picture(job);
  throw new Error("Unknown operation.");
}
// --- end of drawing ---

figma.showUI(__html__, { width: 280, height: 190 });

figma.ui.onmessage = async (message     ) => {
  if (message.type === "load") {
    figma.ui.postMessage({ type: "code", code: (await figma.clientStorage.getAsync("code")) || "" });
  } else if (message.type === "save") {
    await figma.clientStorage.setAsync("code", message.code);
  } else if (message.type === "job") {
    try {
      figma.ui.postMessage({ type: "result", id: message.job.id, ok: true, result: await perform(message.job) });
    } catch (error     ) {
      figma.ui.postMessage({ type: "result", id: message.job.id, ok: false, error: String((error && error.message) || error) });
    }
  }
};
