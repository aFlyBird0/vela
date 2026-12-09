const svgNamespace = "http://www.w3.org/2000/svg";
const displacementScale = 24;

function svgElement(name, attributes) {
  const element = document.createElementNS(svgNamespace, name);
  for (const [key, value] of Object.entries(attributes)) element.setAttribute(key, value);
  return element;
}

// The distance-field and red/green displacement approach follows this write-up:
// https://github.com/childrentime/liquid-glass/blob/main/LIQUID_GLASS_EFFECT_CN.md
function drawDisplacement(context, width, height, radius) {
  const { canvas } = context;
  canvas.width = width;
  canvas.height = height;
  const image = context.createImageData(width, height);
  const pixels = image.data;
  const halfWidth = width / 2;
  const halfHeight = height / 2;
  const rim = Math.min(13, halfHeight * 0.6);

  for (let y = 0, i = 0; y < height; y++) {
    const vertical = y + 0.5 - halfHeight;
    const edgeY = Math.abs(vertical) - halfHeight + radius;
    for (let x = 0; x < width; x++, i += 4) {
      const horizontal = x + 0.5 - halfWidth;
      const edgeX = Math.abs(horizontal) - halfWidth + radius;
      const cornerX = Math.max(edgeX, 0);
      const cornerY = Math.max(edgeY, 0);
      const corner = Math.sqrt(cornerX * cornerX + cornerY * cornerY);
      const distance = corner + Math.min(Math.max(edgeX, edgeY), 0) - radius;
      const fraction = Math.min(1, Math.max(0, 1 + distance / rim));
      const bend = 108 * fraction * fraction * (3 - 2 * fraction);
      const normalX = corner > 0 ? cornerX / corner : Number(edgeX > edgeY);
      const normalY = corner > 0 ? cornerY / corner : Number(edgeY >= edgeX);

      // Sample toward the center at the rim. The middle of the lens is neutral.
      pixels[i] = 128 - bend * normalX * Math.sign(horizontal);
      pixels[i + 1] = 128 - bend * normalY * Math.sign(vertical);
      pixels[i + 3] = 255;
    }
  }

  context.putImageData(image, 0, 0);
  return canvas.toDataURL("image/png");
}

export function installGlassRefraction(surfaces) {
  // WebKit and Gecko keep the CSS blur fallback for SVG backdrop references.
  if (!surfaces.length || !navigator.userAgent.includes("Chrome/") ||
      !CSS.supports("backdrop-filter", "url(#vela-glass)") ||
      !("ResizeObserver" in window)) return;

  const context = document.createElement("canvas").getContext("2d");
  if (!context) return;

  const svg = svgElement("svg", { width: 0, height: 0, "aria-hidden": "true", focusable: "false" });
  svg.style.position = "absolute";
  const defs = svgElement("defs", {});
  svg.append(defs);
  document.body.append(svg);

  const lenses = new Map();
  const observer = new ResizeObserver((entries) => {
    for (const { target } of entries) {
      const lens = lenses.get(target);
      const bounds = target.getBoundingClientRect();
      const width = Math.round(bounds.width);
      const height = Math.round(bounds.height);
      const radius = Math.min(width / 2, height / 2, parseFloat(getComputedStyle(target).borderTopLeftRadius));
      const size = `${width}×${height}×${radius}`;
      if (!width || !height || size === lens.size) continue;

      lens.size = size;
      for (const element of [lens.filter, lens.map]) {
        element.setAttribute("width", width);
        element.setAttribute("height", height);
      }
      lens.map.setAttribute("href", drawDisplacement(context, width, height, radius));
      target.dataset.refracting = "true";
    }
  });
  surfaces.forEach((surface, index) => {
    const id = `vela-glass-${index}`;
    const filter = svgElement("filter", {
      id, x: 0, y: 0, filterUnits: "userSpaceOnUse", "color-interpolation-filters": "sRGB",
    });
    const map = svgElement("feImage", { x: 0, y: 0, result: "displacement", preserveAspectRatio: "none" });
    filter.append(map, svgElement("feDisplacementMap", {
      in: "SourceGraphic", in2: "displacement", scale: displacementScale, xChannelSelector: "R", yChannelSelector: "G",
    }));
    defs.append(filter);
    lenses.set(surface, { filter, map });
    surface.style.setProperty("--glass-refraction", `url(#${id})`);
    observer.observe(surface);
  });
}
