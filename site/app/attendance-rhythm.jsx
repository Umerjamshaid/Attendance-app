"use client";

import { useEffect, useRef, useState } from "react";

const weekCount = 26;
const dayCount = 7;
const levelColors = ["#354d43", "#496f5b", "#70a883", "#a8d4a2", "#d9ed9f"];

function sampleLevel(week, day) {
  const value = (week * 37 + day * 19 + week * day * 3) % 17;
  if (day > 4 && value % 4 !== 0) return 0;
  if (value < 3) return 0;
  return 1 + (value % 4);
}

const cells = Array.from({ length: weekCount * dayCount }, (_, index) => ({
  week: Math.floor(index / dayCount),
  day: index % dayCount,
}));

export function AttendanceRhythm() {
  const mount = useRef(null);
  const [ready, setReady] = useState(false);

  useEffect(() => {
    let disposed = false;
    let renderer;
    let observer;
    let resizeObserver;
    let scene;
    let geometry;
    let material;
    let root;
    let onPointerMove;
    let onPointerLeave;
    let onVisibilityChange;
    let motionQuery;
    let onMotionChange;

    async function start() {
      const element = mount.current;
      if (!element) return;

      try {
        const THREE = await import("three");
        if (disposed) return;

        const rect = element.getBoundingClientRect();
        const width = Math.max(1, rect.width);
        const height = Math.max(1, rect.height);
        motionQuery = window.matchMedia("(prefers-reduced-motion: reduce)");
        let reducedMotion = motionQuery.matches;

        scene = new THREE.Scene();
        const camera = new THREE.PerspectiveCamera(34, width / height, 0.1, 80);
        camera.position.set(0, 10.5, 7.5);
        camera.lookAt(0, 0.1, 0);

        renderer = new THREE.WebGLRenderer({ alpha: true, antialias: true, powerPreference: "low-power" });
        renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.5));
        renderer.setSize(width, height, false);
        renderer.setClearColor(0x000000, 0);
        renderer.domElement.setAttribute("aria-hidden", "true");
        element.appendChild(renderer.domElement);

        scene.add(new THREE.AmbientLight(0xffffff, 1.25));
        const keyLight = new THREE.DirectionalLight(0xffffff, 1.55);
        keyLight.position.set(-4, 8, 7);
        scene.add(keyLight);

        root = new THREE.Group();
        root.rotation.x = -0.03;
        root.rotation.z = -0.035;
        scene.add(root);

        geometry = new THREE.BoxGeometry(0.32, 1, 0.32);
        material = new THREE.MeshStandardMaterial({ roughness: 0.72, metalness: 0.02 });
        const tiles = new THREE.InstancedMesh(geometry, material, cells.length);
        const transform = new THREE.Object3D();
        const color = new THREE.Color();

        cells.forEach(({ week, day }, index) => {
          const level = sampleLevel(week, day);
          const tileHeight = 0.075 + level * 0.073;
          transform.position.set(
            (week - (weekCount - 1) / 2) * 0.355,
            tileHeight / 2,
            (day - (dayCount - 1) / 2) * 0.42,
          );
          transform.scale.set(1, tileHeight, 1);
          transform.updateMatrix();
          tiles.setMatrixAt(index, transform.matrix);
          color.set(levelColors[level]);
          tiles.setColorAt(index, color);
        });
        root.add(tiles);

        const pointer = { x: 0, y: 0 };
        let visible = false;
        onPointerMove = (event) => {
          if (reducedMotion || event.pointerType === "touch") return;
          const bounds = element.getBoundingClientRect();
          pointer.x = ((event.clientX - bounds.left) / bounds.width - 0.5) * 0.7;
          pointer.y = ((event.clientY - bounds.top) / bounds.height - 0.5) * 0.5;
        };
        onPointerLeave = () => {
          pointer.x = 0;
          pointer.y = 0;
        };
        element.addEventListener("pointermove", onPointerMove, { passive: true });
        element.addEventListener("pointerleave", onPointerLeave, { passive: true });

        function resize() {
          const next = element.getBoundingClientRect();
          if (!next.width || !next.height) return;
          renderer.setSize(next.width, next.height, false);
          camera.aspect = next.width / next.height;
          camera.updateProjectionMatrix();
          if (reducedMotion) renderer.render(scene, camera);
        }

        function render(time = 0) {
          if (disposed) return;
          const t = time * 0.001;
          root.rotation.y += (pointer.x * 0.12 - root.rotation.y) * 0.035;
          root.rotation.x += (-0.03 + pointer.y * 0.08 - root.rotation.x) * 0.035;
          root.position.y = Math.sin(t * 0.55) * 0.035;
          renderer.render(scene, camera);
        }

        function syncAnimation() {
          if (!visible || document.hidden) {
            renderer.setAnimationLoop(null);
          } else if (reducedMotion) {
            renderer.render(scene, camera);
          } else {
            renderer.setAnimationLoop(render);
          }
        }

        onMotionChange = (event) => {
          reducedMotion = event.matches;
          syncAnimation();
        };
        motionQuery.addEventListener("change", onMotionChange);

        resizeObserver = new ResizeObserver(resize);
        resizeObserver.observe(element);
        observer = new IntersectionObserver(([entry]) => {
          visible = entry.isIntersecting;
          syncAnimation();
        }, { threshold: 0.05 });
        observer.observe(element);
        onVisibilityChange = () => {
          resize();
          syncAnimation();
        };
        document.addEventListener("visibilitychange", onVisibilityChange);
        render(0);
        if (!disposed) setReady(true);
      } catch {
        setReady(false);
      }
    }

    void start();

    return () => {
      disposed = true;
      observer?.disconnect();
      resizeObserver?.disconnect();
      if (onVisibilityChange) document.removeEventListener("visibilitychange", onVisibilityChange);
      const element = mount.current;
      if (element && onPointerMove) element.removeEventListener("pointermove", onPointerMove);
      if (element && onPointerLeave) element.removeEventListener("pointerleave", onPointerLeave);
      if (motionQuery && onMotionChange) motionQuery.removeEventListener("change", onMotionChange);
      renderer?.setAnimationLoop(null);
      geometry?.dispose();
      material?.dispose();
      renderer?.dispose();
      renderer?.domElement.remove();
    };
  }, []);

  return (
    <div
      className={`rhythm-visual${ready ? " rhythm-rendered" : ""}`}
      ref={mount}
      role="img"
      aria-label="Illustrative attendance rhythm calendar with daily check-in activity across twenty-six weeks."
    >
      <div className="rhythm-fallback" aria-hidden="true">
        {cells.map(({ week, day }) => (
          <span key={`${week}-${day}`} className={`level-${sampleLevel(week, day)}`} />
        ))}
      </div>
    </div>
  );
}
