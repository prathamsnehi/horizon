import {
  BufferGeometry,
  Float32BufferAttribute,
  Mesh,
  OrthographicCamera,
  Points,
  PointsMaterial,
  Scene,
  ShaderMaterial,
  SphereGeometry,
  TextureLoader,
  WebGLRenderer,
} from "three";

// Black Marble is an equirectangular photograph. Keep its city lights warm
// while scattering progressively more blue light toward the limb.
const surface = new ShaderMaterial({
  uniforms: { night: { value: null } },
  vertexShader: `
    varying vec2 atlas;
    varying vec3 n;
    void main(){
      atlas = (uv - vec2(.25,.5)) * 2.;
      n = normalMatrix * normal;
      gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.);
    }`,
  fragmentShader: `
    varying vec2 atlas;
    varying vec3 n;
    uniform sampler2D night;
    void main(){
      vec3 p = normalize(n);
      vec3 map = texture2D(night,atlas).rgb;
      float lights = max(0.,map.r - map.b * .49);
      float sun = exp(-78. * pow(abs(p.x + .083),2.));
      float rim = max(p.z,0.);
      vec3 c = min(map.b,.31) * vec3(.18,.51,.91) + lights * vec3(1.82,1.06,.4);
      c += vec3(.11,.41,.85) * exp(-rim*5.5);
      c += vec3(.55,.82,1.) * exp(-rim*18.);
      c += vec3(1.,.44,.15) * sun * exp(-rim*6.) * 2.;
      gl_FragColor = vec4(c,1.);
    }`,
});

export function mountGlobe(canvas: HTMLCanvasElement) {
  const context = canvas.getContext("webgl2", { alpha: true, antialias: true });
  if (!context) return;
  const renderer = new WebGLRenderer({ canvas, context, alpha: true, antialias: true });
  const scene = new Scene();
  const camera = new OrthographicCamera(-1, 1, 1, -1, 1, 20000);
  camera.position.z = 10000;
  const earth = new Mesh(new SphereGeometry(1, 256, 144), surface.clone());
  scene.add(earth);

  const positions = [];
  const colors = [];
  for (let i = 0; i < 2500; i++) {
    positions.push(Math.random() * 2.2 - 1.1, Math.random() * 2.2 - 1.1, -10);
    const light = Math.random() ** 5 * 0.68 + 0.024;
    colors.push(light * 0.83, light * 0.88, light);
  }
  const stars = new Points(
    new BufferGeometry()
      .setAttribute("position", new Float32BufferAttribute(positions, 3))
      .setAttribute("color", new Float32BufferAttribute(colors, 3)),
    new PointsMaterial({ vertexColors: true, size: 1.15, transparent: true, opacity: 0.68 }),
  );
  scene.add(stars);

  let frame = 0;
  let visible = false;
  let ready = false;
  let paused = false;
  let elapsed = 0;
  let previous = 0;
  let aim = 0;
  let offset = 0;

  function render(time: number) {
    if (!paused) {
      elapsed += Math.min(time - previous, 50) / 1000;
      previous = time;
      offset += (aim - offset) * 0.04;
      earth.rotation.set(
        -0.28,
        -1.72 + 0.072 * Math.sin(elapsed * 0.12) + offset * 0.04,
        -0.09,
        "ZXY",
      );
      stars.position.x = offset * 9;
      stars.rotation.z = 0.018 * Math.sin(elapsed * 0.19);
      stars.material.opacity = 0.63 + 0.12 * Math.sin(elapsed);
    }
    renderer.render(scene, camera);
    if (!canvas.classList.contains("ready")) canvas.classList.add("ready");
    if (!paused) frame = requestAnimationFrame(render);
  }

  function refresh() {
    cancelAnimationFrame(frame);
    if (ready && visible && !document.hidden) frame = requestAnimationFrame(render);
  }

  function resize() {
    const w = canvas.clientWidth;
    const h = canvas.clientHeight;
    if (!w || !h) return;
    renderer.setPixelRatio(Math.min(2, devicePixelRatio, 2400 / w));
    renderer.setSize(w, h, false);
    Object.assign(camera, { left: -w / 2, right: w / 2, top: h / 2, bottom: -h / 2 });
    camera.updateProjectionMatrix();
    const radius = Math.max(0.84 * w, 0.91 * h);
    earth.scale.setScalar(radius);
    earth.position.y = -radius - h * 0.085;
    earth.rotation.set(-0.28, -1.72, -0.09, "ZXY");
    stars.scale.set(w / 2, h / 2, 1);
    refresh();
  }

  function point(event: PointerEvent) {
    aim = event.clientX / innerWidth - 0.5;
  }

  // The atlas covers 90° W to 90° E in the northern hemisphere.
  const texture = new TextureLoader().load("/earth/night.webp", () => {
    ready = true;
    refresh();
  });
  earth.material.uniforms.night.value = texture;
  texture.anisotropy = Math.min(4, renderer.capabilities.getMaxAnisotropy());
  const size = new ResizeObserver(resize);
  size.observe(canvas);
  const visibility = new IntersectionObserver(([entry]) => {
    visible = entry.isIntersecting;
    refresh();
  });
  visibility.observe(canvas);
  document.addEventListener("visibilitychange", refresh);
  window.addEventListener("pointermove", point);
  return {
    pause(value: boolean) {
      paused = value;
      refresh();
    },
    dispose() {
      ready = false;
      cancelAnimationFrame(frame);
      document.removeEventListener("visibilitychange", refresh);
      window.removeEventListener("pointermove", point);
      visibility.disconnect();
      size.disconnect();
      texture.dispose();
      for (const object of [earth, stars]) {
        object.material.dispose();
        object.geometry.dispose();
      }
      renderer.dispose();
    },
  };
}
