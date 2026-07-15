//
//  RecipeCSS.swift
//  RecipeKit
//

enum RecipeCSS {
    static let css = """
    :root {
      color-scheme: light dark;
      --bg: #faf9f7; --fg: #1c1b1a; --muted: #6e6a64; --line: #e4e1db;
      --card: #ffffff; --chip: #efece7; --code: #f2efe9;
      --saved: #1a7f43; --saved-bg: #e3f3e9;
      --pending: #9a6b00; --pending-bg: #fbf0d7;
      --failed: #b3261e; --failed-bg: #fbe3e1;
      --neutral: #5c5852; --neutral-bg: #ecebe8;
      --link: #1d4ed8;
    }
    @media (prefers-color-scheme: dark) {
      :root {
        --bg: #1e1d1b; --fg: #ece9e4; --muted: #a09b93; --line: #38352f;
        --card: #262521; --chip: #33312c; --code: #2d2b26;
        --saved: #6fd39a; --saved-bg: #1d3427;
        --pending: #e8b64c; --pending-bg: #3a2f16;
        --failed: #f2867e; --failed-bg: #42221f;
        --neutral: #b5b0a8; --neutral-bg: #33312c;
        --link: #8ab4f8;
      }
    }
    * { box-sizing: border-box; }
    html, body { margin: 0; padding: 0; }
    body {
      background: var(--bg); color: var(--fg);
      font: 13px/1.5 -apple-system, system-ui, sans-serif;
      padding: 28px 32px 48px;
      -webkit-text-size-adjust: 100%;
    }
    .sheet { max-width: 760px; margin: 0 auto; }
    header.top { display: flex; flex-wrap: wrap; align-items: baseline; gap: 10px; margin-bottom: 6px; }
    header.top h1 { font-size: 15px; font-weight: 600; margin: 0; word-break: break-all; }
    .badge {
      font-size: 10px; font-weight: 700; letter-spacing: 0.08em; text-transform: uppercase;
      padding: 2px 8px; border-radius: 99px;
    }
    .badge--saved   { color: var(--saved);   background: var(--saved-bg); }
    .badge--pending { color: var(--pending); background: var(--pending-bg); }
    .badge--failed  { color: var(--failed);  background: var(--failed-bg); }
    .badge--neutral { color: var(--neutral); background: var(--neutral-bg); }
    .chips { display: flex; flex-wrap: wrap; gap: 6px; margin: 0 0 22px; }
    .chip {
      font-size: 11px; color: var(--muted); background: var(--chip);
      padding: 2px 9px; border-radius: 99px;
    }
    .chip b { color: var(--fg); font-weight: 600; }
    section.prompt { margin: 0 0 10px; }
    section.prompt .label, section.meta h2, section.lineage h2 {
      font-size: 10px; font-weight: 700; letter-spacing: 0.14em; text-transform: uppercase;
      color: var(--muted); margin: 0 0 8px;
    }
    section.prompt .text {
      font-family: ui-serif, "New York", Georgia, serif;
      font-size: 19px; line-height: 1.55; letter-spacing: 0.01em;
      background: var(--card); border: 1px solid var(--line); border-radius: 12px;
      padding: 20px 24px; white-space: pre-wrap;
    }
    section.prompt .text.empty { color: var(--muted); font-style: italic; font-size: 15px; }
    .note {
      margin: 12px 0 0; padding: 10px 16px; font-size: 13px;
      border-left: 3px solid var(--pending); background: var(--pending-bg);
      border-radius: 0 8px 8px 0;
    }
    section.meta, section.lineage { margin-top: 26px; }
    dl { margin: 0; border-top: 1px solid var(--line); }
    dl .row {
      display: grid; grid-template-columns: 168px 1fr; gap: 14px;
      padding: 7px 2px; border-bottom: 1px solid var(--line);
    }
    dt {
      font-size: 11px; font-weight: 600; letter-spacing: 0.04em;
      text-transform: uppercase; color: var(--muted); padding-top: 2px;
    }
    dd { margin: 0; min-width: 0; overflow-wrap: anywhere; }
    code, .url {
      font-family: ui-monospace, "SF Mono", Menlo, monospace; font-size: 12px;
      background: var(--code); padding: 1px 5px; border-radius: 4px;
    }
    a.url { text-decoration: none; }
    a.url code {
      color: var(--link); background: transparent; padding-left: 0;
      text-decoration: underline; text-underline-offset: 2px;
    }
    a.url:hover code { background: var(--code); }
    dd .list { display: flex; flex-direction: column; gap: 3px; }
    ol.lineage { margin: 0; padding: 0 0 0 2px; list-style: none; counter-reset: hop; }
    ol.lineage li {
      counter-increment: hop; position: relative; padding: 8px 12px 8px 34px; margin-bottom: 6px;
      background: var(--card); border: 1px solid var(--line); border-radius: 8px; font-size: 12px;
    }
    ol.lineage li::before {
      content: counter(hop); position: absolute; left: 10px; top: 9px;
      width: 16px; height: 16px; border-radius: 99px; background: var(--chip);
      color: var(--muted); font-size: 10px; font-weight: 700;
      display: flex; align-items: center; justify-content: center;
    }
    ol.lineage .hop-line { display: block; overflow-wrap: anywhere; }
    ol.lineage .hop-line b { font-weight: 600; color: var(--muted); font-size: 10px;
      text-transform: uppercase; letter-spacing: 0.06em; margin-right: 6px; }
    .error-banner {
      margin: 0 0 16px; padding: 12px 16px; border-radius: 8px;
      color: var(--failed); background: var(--failed-bg); font-weight: 600;
    }
    pre.raw {
      background: var(--code); border: 1px solid var(--line); border-radius: 8px;
      padding: 16px; white-space: pre-wrap; overflow-wrap: anywhere;
      font-family: ui-monospace, "SF Mono", Menlo, monospace; font-size: 12px;
    }
    """
}
