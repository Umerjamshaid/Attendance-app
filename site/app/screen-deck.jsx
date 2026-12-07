"use client";

import { useEffect, useLayoutEffect, useRef, useState } from "react";
import gsap from "gsap";
import { Camera, History, Building2 } from "lucide-react";
import { Phone, screens } from "./phone";

const modes = [["Check-in", Camera], ["History", History], ["Admin", Building2]];

// Pointer-origin ripple adapted from Magic UI's Ripple Button (MIT).
function ModeButton({ index, active, select }) {
  const [wave, setWave] = useState(null);
  const [label, Icon] = modes[index];
  useEffect(() => {
    if (!wave) return;
    const timer = setTimeout(() => setWave(null), 500);
    return () => clearTimeout(timer);
  }, [wave]);
  return <button type="button" aria-pressed={active} aria-controls="hero-preview"
    onClick={event => {
      const bounds = event.currentTarget.getBoundingClientRect();
      if (!matchMedia("(prefers-reduced-motion: reduce)").matches)
        setWave({ x: event.detail ? event.clientX - bounds.left : bounds.width / 2,
          y: event.detail ? event.clientY - bounds.top : bounds.height / 2, key: event.timeStamp });
      select(index);
    }}>
    <Icon size={16} aria-hidden="true"/>{label}
    {wave && <i aria-hidden="true" key={wave.key} style={{ left: wave.x, top: wave.y }}/>}
  </button>;
}

export function ScreenDeck() {
  const [active, select] = useState(0);
  const root = useRef(null);
  const previous = useRef(0);
  useLayoutEffect(() => {
    if (previous.current === active) return;
    previous.current = active;
    const media = gsap.matchMedia();
    media.add("(prefers-reduced-motion: no-preference)", () => {
      gsap.from(root.current.querySelector(".deck-face"), {
        y: 16, scale: .97, duration: .38, ease: "power3.out", clearProps: "transform"
      });
    });
    return () => media.revert();
  }, [active]);
  return <div className="deck" ref={root}>
    <div className="deck-modes" role="group" aria-label="Preview an app screen">
      {modes.map(([label], index) => <ModeButton key={label} index={index} active={active === index} select={select}/>)}
    </div>
    <div className="hero-stage" id="hero-preview">
      <div aria-hidden="true" className="hero-shot hero-shot-left"><Phone screen={screens[(active+1)%3]}/></div>
      <div aria-hidden="true" className="hero-shot hero-shot-right"><Phone screen={screens[(active+2)%3]}/></div>
      <div className="hero-shot hero-shot-center"><div className="deck-face"><Phone screen={screens[active]} priority/></div></div>
    </div>
  </div>;
}
