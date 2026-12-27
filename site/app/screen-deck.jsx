"use client";

import { useEffect, useRef, useState } from "react";
import gsap from "gsap";
import { useGSAP } from "@gsap/react";
import { BuildingsIcon, CameraIcon, ClockCounterClockwiseIcon, MapPinIcon, SparkleIcon } from "@phosphor-icons/react";
import { Phone, screens } from "./phone";

const modes = [["Check-in", CameraIcon], ["History", ClockCounterClockwiseIcon], ["Admin", BuildingsIcon]];
const callouts = [["GPS + photo", MapPinIcon], ["3-day streak", SparkleIcon], ["2 checked in", BuildingsIcon]];
gsap.registerPlugin(useGSAP);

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
    <Icon size={17} weight="regular" aria-hidden="true" />{label}
    {wave && <i aria-hidden="true" key={wave.key} style={{ left: wave.x, top: wave.y }}/>}
  </button>;
}

export function ScreenDeck() {
  const [active, select] = useState(0);
  const [label, Icon] = callouts[active];
  const root = useRef(null);
  useGSAP(() => {
    const media = gsap.matchMedia();
    media.add("(prefers-reduced-motion: no-preference)", () => {
      gsap.from(".deck-face, .stamp", {
        y: 16,
        stagger: 0.09,
        scale: 0.97,
        duration: 0.42,
        ease: "power3.out",
        clearProps: "transform",
      });
    });
    return () => media.revert();
  }, { scope: root, dependencies: [active], revertOnUpdate: true });
  return <div className="deck" ref={root}>
    <div className="deck-modes" role="group" aria-label="Preview an app screen">
      {modes.map(([label], index) => <ModeButton key={label} index={index} active={active === index} select={select}/>)}
    </div>
    <div className="hero-stage" id="hero-preview">
      <div className="hero-shot">
        <div className="deck-face"><Phone screen={screens[active]} priority gallery/></div>
        <div className="stamp" aria-live="polite">
          <Icon aria-hidden="true" size={32} weight="bold"/>{label}
        </div>
        <div className="rays" aria-hidden="true"><i/><i/><i/></div>
      </div>
    </div>
  </div>;
}
