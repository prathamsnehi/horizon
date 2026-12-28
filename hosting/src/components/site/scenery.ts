import {
  CanvasTexture,
  CircleGeometry,
  CylinderGeometry,
  Group,
  MeshBasicMaterial,
  MeshMatcapMaterial,
  SRGBColorSpace,
  TorusGeometry,
  Mesh,
  OrthographicCamera,
  PlaneGeometry,
  Scene,
  ShaderMaterial,
  WebGLRenderer,
} from "three";

// An oblique relief map with contours drawn at constant elevations.
function terrain() {
  const geometry = new PlaneGeometry(6, 5, 200, 180);
  const points = geometry.attributes.position;
  for (let i = 0; i < points.count; i++) {
    const x = points.getX(i);
    const y = points.getY(i);
    const ridge = Math.sin(3 * x + Math.cos(y * 4)) * Math.sin(2 * y + x);
    const hills = Math.sin(7 * x - 5 * y) + Math.cos(6 * y + Math.sin(8 * x));
    points.setZ(i, ridge * 0.21 + hills * 0.045 + Math.sin(13 * x - 9 * y) * 0.012);
  }
  const material = new ShaderMaterial({
    transparent: true,
    vertexShader: `
      varying float level;
      void main(){
        level = position.z * 54.;
        gl_Position = projectionMatrix * modelViewMatrix * vec4(position,1.);
      }`,
    fragmentShader: `
      varying float level;
      void main(){
        float line = abs(fract(level) - .5);
        float width = max(.02,fwidth(level));
        float opacity = (1.-smoothstep(.0,width,line)) / (1. + 3.*width);
        gl_FragColor = vec4(.52,.73,.96,.08+.55*opacity);
      }`,
  });
  const map = new Mesh(geometry, material);
  map.rotation.x = -1.02;
  return {
    object: map,
    move: (progress: number) => {
      map.rotation.z = 0.3 + progress * 0.25;
    },
    dispose: () => {
      geometry.dispose();
      material.dispose();
    },
  };
}

// A printed compass face beneath separate brass rings and a pivoting needle.
function compass() {
  const dial = document.createElement("canvas");
  dial.width = dial.height = 768;
  const ctx = dial.getContext("2d")!;
  ctx.translate(384, 384);
  ctx.fillStyle = "#10182a";
  ctx.fillRect(-384, -384, 768, 768);
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  ctx.font = "500 42px Inter, sans-serif";
  for (let i = 0; i < 120; i++) {
    ctx.fillStyle = i === 0 ? "#ffac80" : "#fbebd8";
    ctx.fillRect(-1.5, -362, 3, i % 5 ? 12 : 32);
    if (i % 30 === 0) ctx.fillText("NESW"[i / 30], 0, -282);
    ctx.rotate(Math.PI / 60);
  }
  const texture = new CanvasTexture(dial);
  texture.colorSpace = SRGBColorSpace;
  const face = new Mesh(new CircleGeometry(0.96, 128), new MeshBasicMaterial({ map: texture }));
  const brass = new MeshMatcapMaterial({ color: 0xffc59e });
  const rim = new Mesh(new TorusGeometry(0.974, 0.047, 20, 128), brass);
  const trim = new Mesh(new TorusGeometry(0.606, 0.006, 8, 128), brass);
  const base = new Mesh(new CylinderGeometry(1, 0.96, 0.13, 128), brass);
  base.rotation.x = Math.PI / 2;
  base.position.z = -0.07;
  const needle = new Group();
  for (const north of [true, false]) {
    const hand = new Mesh(
      new CylinderGeometry(0, 0.14, 0.64, 4),
      new MeshMatcapMaterial({ color: north ? 0xff8c57 : 0xfff5df, flatShading: true }),
    );
    hand.rotation.z = north ? 0 : Math.PI;
    hand.position.set(0, north ? 0.32 : -0.32, 0.14);
    needle.add(hand);
  }
  const hub = new Mesh(new TorusGeometry(0.055, 0.032, 16, 64), brass);
  hub.position.z = 0.27;
  const compass = new Group();
  compass.add(base, face, rim, trim, needle, hub);
  compass.rotation.set(-0.62, 0.12, 0.24);
  return {
    object: compass,
    move(progress: number) {
      compass.rotation.y = 0.12 + progress * 0.3;
      needle.rotation.z = -0.85 - Math.sin(progress * 5) * 0.55;
    },
    dispose() {
      texture.dispose();
      compass.traverse((child) => {
        if (child instanceof Mesh) {
          child.geometry.dispose();
          child.material.dispose();
        }
      });
    },
  };
}

export function mountScenery(
  canvas: HTMLCanvasElement,
  kind: "terrain" | "compass",
  paused: boolean,
) {
  const context = canvas.getContext("webgl2", { alpha: true });
  if (!context) return;
  const renderer = new WebGLRenderer({ canvas, context, alpha: true });
  const camera = new OrthographicCamera(-1, 1, 1, -1, 0.1, 12);
  camera.position.z = 6;
  const scene = new Scene();
  const art = kind === "compass" ? compass() : terrain();
  scene.add(art.object);
  function draw() {
    const box = canvas.getBoundingClientRect();
    if (box.bottom < 0 || box.top > innerHeight || !box.height) return;
    art.move(paused ? 0 : box.top / innerHeight);
    renderer.render(scene, camera);
  }
  renderer.setPixelRatio(kind === "compass" ? 2 : 1);
  const resize = new ResizeObserver(() => {
    const w = canvas.clientWidth,
      h = canvas.clientHeight;
    if (!h) return;
    renderer.setSize(w, h, false);
    camera.right = w / h;
    camera.left = -camera.right;
    camera.updateProjectionMatrix();
    draw();
  });
  resize.observe(canvas);
  window.addEventListener("scroll", draw, { passive: true });
  return () => {
    resize.disconnect();
    window.removeEventListener("scroll", draw);
    art.dispose();
    renderer.dispose();
  };
}
