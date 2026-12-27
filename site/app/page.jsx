import { Fragment } from "react";
import {
  AndroidLogoIcon,
  DownloadSimpleIcon,
  ArrowUpRightIcon,
  CameraIcon,
  EnvelopeSimpleIcon,
  GithubLogoIcon,
  PlusIcon,
  ShieldCheckIcon,
} from "@phosphor-icons/react/ssr";
import { Motion } from "./motion";
import { ScreenDeck } from "./screen-deck";
import { Tour } from "./tour";
import { AttendanceRhythm } from "./attendance-rhythm";

const repo = "https://github.com/Umerjamshaid/Attendance-app";
const base = process.env.NEXT_PUBLIC_BASE_PATH || "";
const approvedApk = process.env.ATTENDANCE_APK_URL;

function releaseUrl(raw) {
  if (!raw) return null;
  const url = new URL(raw);
  if (url.protocol !== "https:" || url.username || url.password || url.search || url.hash) {
    throw new Error("ATTENDANCE_APK_URL must be a public HTTPS download URL with no credentials or query.");
  }
  if (!url.pathname.endsWith(".apk")) throw new Error("ATTENDANCE_APK_URL must point to an APK.");
  return url.href;
}

const apk = releaseUrl(approvedApk);

const steps = [
  {
    title: "Join your office",
    text: "Your office admin invites you. Sign in, then choose the office you’re checking in to.",
    icon: EnvelopeSimpleIcon,
  },
  {
    title: "Record a check-in",
    text: "Take a photo in the app. The time and location are recorded with your submission.",
    icon: CameraIcon,
  },
  {
    title: "Review the record",
    text: "See your own history. Office admins can review their team’s check-ins and the associated evidence.",
    icon: ShieldCheckIcon,
  },
];

const questions = [
  {
    question: "Can I try it without an office account?",
    answer: "Yes. Choose Explore demo on the sign-in screen. The demo uses sample data, does not request camera or location access, and does not submit check-ins.",
  },
  {
    question: "When is location collected?",
    answer: "The app requests location for a live check-in. This website does not request your location or access employee records.",
  },
  {
    question: "Who can see my check-in evidence?",
    answer: "Authorized admins can review check-in evidence for the office they manage. Office access is scoped to membership.",
  },
  {
    question: "Where can I get the app?",
    answer: "Android test builds and release notes are on GitHub. You can also build the demo from source. A live office account requires an invitation.",
  },
];

function Wordmark() {
  return (
    <a className="wordmark" href="#top" aria-label="P Attendance home">
      <img src={`${base}/brand/icon.png`} alt="" width="38" height="38" />
      <span>P Attendance</span>
    </a>
  );
}

function SectionTitle({ children }) {
  return (
    <h2 data-reveal aria-label={children}>
      {children.split(" ").map((word, index) => (
        <Fragment key={index}>
          {index > 0 ? " " : ""}
          <span aria-hidden="true">{word}</span>
        </Fragment>
      ))}
    </h2>
  );
}

export default function Home() {
  return (
    <Motion>
      <>
      <a className="skip-link" href="#main">Skip to content</a>
      <div className="hero" id="top">
        <img className="meadow" src={`${base}/brand/meadow.webp`} alt="" fetchPriority="high" />
        <header className="wrap topbar">
          <Wordmark />
          <nav aria-label="Main navigation">
            <a className="nav-section" href="#features">Features</a>
            <a className="nav-section" href="#workflow">How it works</a>
            <a className="nav-section" href="#questions">FAQ</a>
            <a className="nav-download" href="#get">Get the app <DownloadSimpleIcon size={18} weight="bold" aria-hidden="true" /></a>
          </nav>
        </header>
        <div className="wrap hero-layout">
        <div className="hero-copy">
          <h1 data-hero-title aria-label="Attendance in one photo.">
            <span aria-hidden="true">Attendance</span><br />
            <span aria-hidden="true">in </span>{" "}<span className="underlined" aria-hidden="true">one photo.</span>
          </h1>
          <p data-hero-copy>Check in with a photo, track your workdays, and see who’s in across all your offices.</p>
          <div className="actions hero-actions" data-hero-actions>
            <a className="button button-forest" href={apk || `${repo}/releases/latest`}>
              <AndroidLogoIcon size={23} weight="fill" aria-hidden="true" /> Get for Android
            </a>
            <a className="button button-outline" href={repo}>
              <GithubLogoIcon size={22} weight="fill" aria-hidden="true" /> GitHub
            </a>
          </div>
        </div>
        <ScreenDeck />
        </div>
      </div>
      <main id="main">
        <section id="features" className="feature-band">
          <div className="wrap">
            <div className="section-intro">
              <SectionTitle>A closer look at P Attendance.</SectionTitle>
              <p>Employees see their own records. Admins see the offices they manage.</p>
            </div>
            <Tour />
          </div>
        </section>
        <section id="rhythm" className="rhythm-band" aria-labelledby="rhythm-title">
          <div className="wrap rhythm-layout">
            <div className="rhythm-copy">
              <p className="eyebrow">Attendance rhythm</p>
              <h2 id="rhythm-title" data-reveal>
                {"A clearer view of the workweek.".split(" ").map((word, index) => (
                  <Fragment key={index}>
                    {index > 0 ? " " : ""}
                    <span aria-hidden="true">{word}</span>
                  </Fragment>
                ))}
              </h2>
              <p>Scan a team’s check-in pattern over time, then open the records that need a closer look.</p>
              <div className="rhythm-legend" aria-label="Attendance activity intensity: less to more">
                <span>Less</span>
                {[0, 1, 2, 3, 4].map((level) => <span key={level} className={`rhythm-swatch level-${level}`} />)}
                <span>More</span>
              </div>
              <p className="rhythm-note">Illustrative sample. No employee data is shown here.</p>
            </div>
            <AttendanceRhythm />
          </div>
        </section>
        <section id="workflow" className="workflow-band">
          <div className="wrap">
            <div className="section-intro">
              <SectionTitle>How it works.</SectionTitle>
            </div>
            <ol className="steps">
              {steps.map(({ title, text, icon: Icon }, index) => (
                <li key={title}>
                  <div className="step-mark"><Icon aria-hidden="true" size={26} weight="regular" /><span aria-hidden="true">0{index + 1}</span></div>
                  <h3>{title}</h3>
                  <p>{text}</p>
                </li>
              ))}
            </ol>
          </div>
        </section>
        <section className="faq-band" id="questions">
          <div className="wrap faq-layout">
            <SectionTitle>Before you try it.</SectionTitle>
            <div>
              {questions.map(({ question, answer }) => (
                <details key={question}>
                  <summary>{question}<PlusIcon size={21} aria-hidden="true" /></summary>
                  <p>{answer}</p>
                </details>
              ))}
            </div>
          </div>
        </section>
        <section id="get" className="get-band">
          <div className="wrap section-intro">
            <img className="get-mark" src={`${base}/brand/icon.png`} alt="" width="64" height="64" loading="lazy" />
            <SectionTitle>Try P Attendance.</SectionTitle>
            <p>Open the demo to look around, or ask your office admin for an invitation to check in for real.</p>
            <div className="actions">
              <a className="button button-forest" href={apk || `${repo}/releases`}>
                <AndroidLogoIcon size={19} weight="fill" aria-hidden="true" /> {apk ? "Download Android APK" : "Browse Android releases"}
              </a>
              <a className="button button-paper" href={`${repo}#try-the-demo`}>
                Build the demo <ArrowUpRightIcon size={18} aria-hidden="true" />
              </a>
            </div>
          </div>
        </section>
      </main>
      <footer className="footer">
        <div className="wrap footer-inner">
          <div>
            <Wordmark />
            <p>Built by <a href="https://github.com/Umerjamshaid">Umer Jamshaid</a>.</p>
          </div>
          <nav aria-label="Footer navigation">
            <a href={repo}>Source</a>
            <a href={`${repo}/issues`}>Report an issue</a>
            <a href="#questions">Questions</a>
          </nav>
        </div>
      </footer>
      </>
    </Motion>
  );
}
