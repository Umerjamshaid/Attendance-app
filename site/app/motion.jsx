"use client";

import { useRef } from "react";
import gsap from "gsap";
import { useGSAP } from "@gsap/react";
import { ScrollTrigger } from "gsap/ScrollTrigger";
import Lenis from "lenis";

gsap.registerPlugin(useGSAP, ScrollTrigger);

export function Motion({ children }) {
  const root = useRef(null);

  useGSAP(() => {
    const media = gsap.matchMedia();
    media.add("(prefers-reduced-motion: no-preference)", () => {
      const lenis = new Lenis({ autoRaf: false, anchors: false });
      const tick = (seconds) => lenis.raf(seconds * 1000);
      lenis.on("scroll", ScrollTrigger.update);
      gsap.ticker.add(tick);

      gsap.timeline({ defaults: { ease: "power3.out" } })
        .from("[data-hero-title] span", { y: 18, opacity: 0, duration: 0.72, stagger: 0.08 })
        .from("[data-hero-copy], [data-hero-actions]", { y: 12, opacity: 0, duration: 0.55, stagger: 0.09 }, 0.16)
        .from(".hero-shot .phone", { y: 38, opacity: 0.5, duration: 0.85, stagger: 0.1 }, 0.2);

      root.current?.querySelectorAll("[data-reveal]").forEach((heading) => {
        gsap.from(heading.children, {
          y: 17,
          opacity: 0,
          duration: 0.62,
          stagger: 0.055,
          ease: "power2.out",
          scrollTrigger: { trigger: heading, start: "top 88%", once: true },
        });
      });

      root.current?.querySelectorAll(".steps li").forEach((step, index) => {
        gsap.from(step, {
          y: 18,
          opacity: 0,
          duration: 0.58,
          delay: index * 0.07,
          ease: "power2.out",
          scrollTrigger: { trigger: step, start: "top 91%", once: true },
        });
      });

      let active = true;
      document.fonts.ready.then(() => {
        if (active) ScrollTrigger.refresh();
      });

      return () => {
        active = false;
        gsap.ticker.remove(tick);
        lenis.destroy();
      };
    });

    media.add("(min-width: 641px) and (prefers-reduced-motion: no-preference)", () => {
      gsap.timeline({
        scrollTrigger: {
          trigger: ".hero",
          start: "top top",
          end: "bottom top",
          scrub: 0.65,
        },
        defaults: { ease: "none" },
      })
        .to(".hero-shot-left", { x: -47, y: -20, rotation: -15 }, 0)
        .to(".hero-shot-right", { x: 47, y: -20, rotation: 15 }, 0)
        .to(".hero-shot-center", { y: -32 }, 0);
    });

    return () => media.revert();
  }, { scope: root });

  return <div className="motion-root" ref={root}>{children}</div>;
}
