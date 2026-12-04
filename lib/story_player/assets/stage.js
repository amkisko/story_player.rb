async (call, css) => {
  const key = Symbol.for("demoStage.player");
  try {
    if (await call("state") === false || window[key]) return;
  } catch { return; }
  const events = new AbortController();
  const host = document.createElement("div");
  host.id = "demo-stage-player";
  const shadow = host.attachShadow({mode: "open"});
  const style = new CSSStyleSheet();
  style.replaceSync(css);
  shadow.adoptedStyleSheets = [style];
  shadow.innerHTML = `
    <section class="pane" aria-label="Story Player" hidden>
      <div class="heading">
        <div class="caption"><strong></strong><span class="position"></span></div>
        <strong class="outcome" aria-live="polite" hidden></strong>
        <button type="button" data-action="hide" aria-label="Hide controls" title="Hide controls">Hide</button>
      </div>
      <progress aria-label="Demo progress"></progress>
      <p role="status"></p>
      <div class="controls">
        <button type="button" data-action="back" aria-label="Backward" title="Previous visited step">⏮</button>
        <button type="button" disabled data-action="play" aria-label="Play" title="Restore the current test step and resume">▶</button>
        <button type="button" data-action="pause" aria-label="Pause" title="Pause">⏸</button>
        <button type="button" data-action="stop" aria-label="Stop" title="Pause and return to the first step">⏹</button>
        <button type="button" disabled data-action="forward" aria-label="Forward" title="Next step">⏭</button>
        <button type="button" data-action="restore" aria-label="Restore" title="Restore this step">↺</button>
        <button type="button" data-action="finish" hidden>Check result</button>
        <select aria-label="Go to a visited step" title="Go to a visited step"></select>
        <select aria-label="Speed" title="Playback speed">
          <option value="0.25">0.25×</option><option value="0.5">0.5×</option>
          <option value="1" selected>1×</option><option value="1.5">1.5×</option><option value="2">2×</option>
        </select>
      </div>
      <div class="review" hidden>
        <div class="controls">
          <button type="button" data-action="history" hidden>Run history</button>
          <button type="button" data-action="close-story">Close story</button>
        </div>
        <fieldset class="playlist" hidden>
          <legend>Playlist</legend>
          <div class="controls">
            <button type="button" data-action="previous-story" aria-label="Previous story" title="Previous story">Previous</button>
            <button type="button" data-action="replay-story" aria-label="Replay story" title="Replay story">Replay</button>
            <button type="button" data-action="next-story" aria-label="Next story" title="Next story">Next</button>
            <select aria-label="Choose a story"></select>
            <button type="button" data-action="open-story">Open story</button>
          </div>
        </fieldset>
      </div>
    </section>
    <button type="button" class="reopen" aria-label="Show controls" hidden>Story Player</button>
  `;

  const find = selector => shadow.querySelector(selector);
  const pane = find(".pane");
  const reopen = find(".reopen");
  const seek = find('[aria-label="Go to a visited step"]');
  const speed = find('[aria-label="Speed"]');
  const signal = events.signal;
  const storySelect = find('[aria-label="Choose a story"]');
  const playlistPanel = find(".playlist");
  let playlistRendered = false;
  let state;
  let hidden = false;
  try { hidden = sessionStorage.getItem("demoStage.controlsHidden") === "1"; } catch {}

  function show() {
    pane.hidden = !state || hidden;
    reopen.hidden = !state || !hidden;
  }

  function renderReview(view) {
    const review = view.mode === "review";
    pane.classList.toggle("reviewing", review);
    find(".review").hidden = !review;
    find(".pane > .controls").hidden = review;
    find("progress").hidden = review;
    const result = find(".outcome");
    result.hidden = !review;
    if (!review) return;

    result.textContent = view.outcome[0].toUpperCase() + view.outcome.slice(1);
    result.dataset.outcome = view.outcome;
    find('[data-action="history"]').hidden = !view.history;
    const close = find('[data-action="close-story"]');
    close.textContent = view.playlist ? "Exit playlist" : "Close story";
    playlistPanel.hidden = !view.playlist;
    if (!view.playlist || playlistRendered) return;

    const {titles, current, outcomes} = view.playlist;
    titles.forEach((title, index) => {
      const outcome = index === current ? view.outcome : outcomes[index];
      storySelect.add(new Option(`${index + 1}. ${title} · ${outcome || "queued"}`, index));
    });
    storySelect.value = current;
    find('[data-action="previous-story"]').disabled = current === 0;
    find('[data-action="next-story"]').disabled = current === titles.length - 1;
    playlistRendered = true;
  }

  function render(view) {
    if (!view || (state && state.revision >= view.revision)) return;
    state = view;
    const recovering = view.mode === "recovering";
    const playing = view.mode === "playing";
    const progress = find("progress");
    progress.max = view.total;
    progress.value = view.cursor + 1;
    find("strong").textContent = view.title;
    const position = find(".position");
    position.hidden = !view.label;
    position.textContent = view.mode === "review"
      ? `Last step · ${view.label}`
      : `Step ${view.cursor + 1} / ${view.total}${view.final ? "" : "+"} · ${view.label}`;
    find("[role=status]").textContent = view.status;
    find('[data-action="play"]').disabled = playing || recovering || view.final;
    find('[data-action="pause"]').disabled = !playing;
    find('[data-action="back"]').disabled = recovering || view.cursor === 0;
    find('[data-action="forward"]').disabled = recovering || (view.final && view.cursor === view.count - 1);
    find('[data-action="finish"]').hidden = !view.final;
    find('[data-action="finish"]').disabled = recovering;
    find('[data-action="stop"]').disabled = recovering;
    find('[data-action="restore"]').disabled = recovering;
    while (seek.options.length < view.count) {
      const index = seek.options.length;
      seek.add(new Option(`Step ${index + 1}`, index));
    }
    seek.value = view.cursor;
    seek.disabled = recovering || view.count < 2;
    speed.value = view.speed;
    speed.disabled = recovering;
    renderReview(view);
    show();
  }

  function setHidden(value) {
    hidden = value;
    try { sessionStorage.setItem("demoStage.controlsHidden", value ? "1" : "0"); } catch {}
    show();
    (value ? reopen : find('[data-action="hide"]')).focus();
  }

  async function send(action, value) {
    try {
      if (await call(action, {gate: state.gate, value})) return;
    } catch {
      // A navigation can replace the page before a command is acknowledged.
    }
    find("[role=status]").textContent = "That control is unavailable. Try again.";
  }

  pane.addEventListener("click", event => {
    const action = event.target.closest("button")?.dataset.action;
    if (action === "hide") setHidden(true);
    else if (action && state.mode === "review" && state.playlist && action.endsWith("-story") && action !== "close-story") {
      const current = state.playlist.current;
      const index = ({
        "previous-story": current - 1,
        "next-story": current + 1,
        "replay-story": current,
        "open-story": Number(storySelect.value)
      })[action];
      void send("select-story", index);
    } else if (action) void send(action);
  }, {signal});
  pane.addEventListener("keydown", event => {
    if (event.key === "Escape") setHidden(true);
    if (event.target.tagName !== "BUTTON" || state.mode === "review") return;
    const action = ({ArrowLeft: "back", ArrowRight: "forward"})[event.key];
    if (action && !find(`[data-action="${action}"]`).disabled) {
      event.preventDefault();
      void send(action);
    }
  }, {signal});
  reopen.addEventListener("click", () => setHidden(false), {signal});
  seek.addEventListener("change", () => void send("seek", Number(seek.value)), {signal});
  speed.addEventListener("change", () => void send("speed", Number(speed.value)), {signal});

  const mount = () => {
    if (!host.isConnected && document.documentElement) document.documentElement.append(host);
  };
  window[key] = {
    render,
    close() {
      events.abort();
      host.remove();
      delete window[key];
    }
  };
  if (document.documentElement) mount();
  else document.addEventListener("DOMContentLoaded", mount, {once: true, signal});
  try { render(await call("state")); } catch { /* The run has already closed. */ }
}
