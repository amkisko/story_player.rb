async (call, styles, createElementPicker, createAccessibility, { chapter, surfaceAttribute, anchorAttribute }) => {
  const mounted = Symbol.for("demoStage.annotations")
  if (window[mounted]) return
  try {
    if (!(await call("active"))) return
  } catch {
    return
  }
  if (!document.body) await new Promise(resolve => document.addEventListener("DOMContentLoaded", resolve, { once: true }))

  const host = document.createElement("div")
  host.id = "demo-stage-annotations"
  const shadow = host.attachShadow({ mode: "open" })
  const stylesheet = new CSSStyleSheet()
  stylesheet.replaceSync(styles)
  shadow.adoptedStyleSheets = [stylesheet]
  const icon = path => `<svg aria-hidden="true" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"><path d="${path}"/></svg>`
  const closeIcon = icon("M6 18 18 6M6 6l12 12")
  const warningIcon = icon("M12 3 2 21h20L12 3Zm0 6v5m0 3h.01")
  shadow.innerHTML = `
    <div class="pins" aria-label="Annotation pins"></div>
    <button type="button" class="launcher" aria-label="Annotations" title="Annotations" aria-haspopup="dialog" aria-expanded="false" aria-controls="annotation-note">
      ${icon("M20.25 8.511c.884.284 1.5 1.128 1.5 2.097v4.286c0 1.136-.845 2.1-1.977 2.193-.34.028-.681.052-1.023.072V20.25L15.75 17.25h-3.396c-1.127 0-2.073-.844-2.169-1.977m10.065-6.762a2.094 2.094 0 0 0-.476-.09 48.91 48.91 0 0 0-7.421 0c-1.13.093-1.976 1.056-1.976 2.19v4.662m9.873-6.762V6.5c0-1.622-1.151-3.025-2.76-3.234a48.29 48.29 0 0 0-12.48 0C3.401 3.475 2.25 4.878 2.25 6.5v5.25c0 1.622 1.151 3.025 2.76 3.234.329.043.659.082.99.117V18l3.024-3.024")}
    </button>
    <div class="picker" hidden>
      <span role="status">Click an element, or focus it and press Enter.</span>
      <button type="button">Cancel selection</button>
    </div>
    <div class="highlight" aria-hidden="true" hidden></div>
    <dialog id="annotation-note" aria-labelledby="annotations-title">
      <header>
        <h2 id="annotations-title">Annotations</h2>
        <button type="button" data-close aria-label="Close annotations" title="Close annotations">${closeIcon}</button>
      </header>
      <form>
        <div class="reference" hidden>
          <div class="reference-content">
            <span class="reference-label"></span>
            <div class="targeting" hidden></div>
          </div>
          <button type="button" data-clear aria-label="Clear selection" title="Clear selection">${closeIcon}</button>
        </div>
        <label class="comment-label" for="annotation-comment">Comment</label>
        <textarea id="annotation-comment" rows="2" maxlength="10000" required></textarea>
        <div class="actions">
          <button type="button" data-select aria-label="Select element" title="Select element">
            ${icon("M15 15l-2 5L9 9l11 4-5 2Zm0 0 4 4M7.188 2.688l1.087 2.897m-2.69 2.69L2.688 7.188m11.66-2.585-2.122 2.122m-5.5 5.5-2.122 2.122")}
          </button>
          <button type="submit" class="primary" aria-label="Save comment" title="Save comment">
            ${icon("M12 4.5v15m7.5-7.5h-15")}
          </button>
        </div>
      </form>
      <p class="status" role="status"></p>
      <details hidden>
        <summary>Saved comments</summary>
        <ol aria-label="Comments on this page"></ol>
      </details>
    </dialog>
  `
  document.documentElement.append(host)

  const find = selector => shadow.querySelector(selector)
  const dialog = find("dialog")
  const launcher = find(".launcher")
  const comment = find("textarea")
  const save = find("[type=submit]")
  const status = find(".status")
  const pinsLayer = find(".pins")
  const pinRefs = new WeakMap()
  const events = new AbortController()
  let page
  let selected
  let listed = []
  let focusKey
  let warningIndex = 0

  const targetingHints = {
    name: "Name the control with visible text, an associated label, or aria-label for an icon-only control.",
    duplicate: "Give repeated controls distinct accessible names or move them into named regions.",
    identifier: "Add a stable ID or data-testid to keep the pin attached after a reload.",
    native: "Use a native button or link so people can activate the action with the keyboard.",
    hidden: "Remove aria-hidden if people using assistive technology need this control.",
    missing: "Return to the page state where you added this comment, then try Show element again."
  }
  const referenceKey = reference => {
    const anchor = reference?.accessibility
    if (anchor?.strategy === "semantic") return JSON.stringify(anchor.path)
    if (anchor?.strategy === "position") return anchor.key
    return reference?.selector
  }

  const showTargeting = (container, reference, problem) => {
    const anchor = reference?.accessibility
    const path = Array.isArray(anchor?.path) ? anchor.path : []
    const hints = Array.isArray(anchor?.hints) ? anchor.hints : []
    const warnings = [...new Set([...hints, problem])].filter(hint => Object.hasOwn(targetingHints, hint))
    container.replaceChildren()
    container.hidden = !path.length && !warnings.length

    if (path.length) {
      const breadcrumb = document.createElement("p")
      breadcrumb.className = "breadcrumb"
      breadcrumb.title = "Accessibility path"
      breadcrumb.textContent = path.filter(segment => segment?.role)
        .map(({ role, name }) => name ? `${role} "${name}"` : role).join(" › ")
      container.append(breadcrumb)
    }
    if (!warnings.length) return

    const button = document.createElement("button")
    button.type = "button"
    button.className = "targeting-warning"
    button.title = "Targeting warnings"
    button.setAttribute("aria-label", button.title)
    button.setAttribute("aria-expanded", "false")
    button.innerHTML = warningIcon

    const list = document.createElement("ul")
    list.id = `annotation-warning-${++warningIndex}`
    list.hidden = true
    button.setAttribute("aria-controls", list.id)
    button.addEventListener("click", () => {
      list.hidden = !list.hidden
      button.setAttribute("aria-expanded", String(!list.hidden))
      schedulePosition()
    })
    for (const warning of warnings) {
      const item = document.createElement("li")
      item.textContent = targetingHints[warning]
      list.append(item)
    }
    container.append(button, list)
    return button
  }

  const showReference = reference => {
    selected = reference
    find(".reference").hidden = !selected
    const referenceLabel = find(".reference-label")
    referenceLabel.hidden = !!selected?.accessibility?.path?.length
    referenceLabel.textContent = selected?.label || ""
    referenceLabel.title = referenceLabel.textContent
    const targeting = find("form .targeting")
    showTargeting(targeting, selected)
    schedulePosition()
  }

  const currentPage = () => ({
    page: location.pathname,
    surface: surfaceAttribute ? document.querySelector(`[${surfaceAttribute}]`)?.getAttribute(surfaceAttribute) || null : null,
  })
  const pageKey = ({ page, surface }) => JSON.stringify([chapter, page, surface])
  const draftKey = () => `demoStage.annotation:${pageKey(page)}`
  const storeDraft = () => {
    try {
      if (comment.value || selected) {
        sessionStorage.setItem(draftKey(), JSON.stringify({ comment: comment.value, element: selected }))
      } else {
        sessionStorage.removeItem(draftKey())
      }
    } catch {
      // Browser storage can be disabled. The open form still keeps the draft.
    }
  }
  const restoreDraft = () => {
    const current = currentPage()
    if (page && pageKey(page) === pageKey(current)) return
    page = current
    focusKey = null
    listed = []
    renderPins([])
    let draft
    try {
      draft = JSON.parse(sessionStorage.getItem(draftKey()))
    } catch {
      draft = null
    }
    comment.value = draft?.comment || ""
    showReference(draft?.element || null)
  }

  const elementPicker = createElementPicker(host, find(".picker"), find(".highlight"), events.signal, anchorAttribute, createAccessibility(), reference => {
    pinsLayer.hidden = false
    if (reference) {
      showReference(reference)
      storeDraft()
    }
    showNote()
    schedulePosition()
  })

  let positionFrame
  function schedulePosition() {
    if (positionFrame === undefined) positionFrame = requestAnimationFrame(positionChrome)
  }
  function pointOn(element, reference) {
    const rect = element.getBoundingClientRect()
    const x = Number.isFinite(reference?.x) ? reference.x : 0.5
    const y = Number.isFinite(reference?.y) ? reference.y : 0.5
    return { left: rect.left + rect.width * x, top: rect.top + rect.height * y }
  }
  function positionChrome() {
    positionFrame = undefined
    const controls = document.querySelector("#demo-stage-player")?.shadowRoot?.querySelector(".pane")
    const clearance = controls?.getBoundingClientRect().height || 0
    host.style.setProperty("--demo-controls-height", `${clearance}px`)
    for (const pin of pinsLayer.querySelectorAll(".pin")) {
      const reference = pinRefs.get(pin)
      const target = reference && elementPicker.locate(reference)
      if (!target) {
        pin.hidden = true
        continue
      }
      const { left, top } = pointOn(target, reference)
      pin.style.left = `${left}px`
      pin.style.top = `${top}px`
      pin.hidden = false
      pin.toggleAttribute("data-active", focusKey === referenceKey(reference))
    }
    if (!dialog.open) return

    const target = selected && elementPicker.locate(selected)
    const rect = target?.getBoundingClientRect()
    const { clientWidth, clientHeight } = document.documentElement
    const gap = 8
    const bottom = clientHeight - clearance - (clearance ? 12 : 0)
    if (!rect || rect.right < 0 || rect.left > clientWidth || rect.bottom < 0 || rect.top > clientHeight) {
      dialog.removeAttribute("data-anchored")
      return
    }

    const { width, height } = dialog.getBoundingClientRect()
    const right = rect.right + gap
    const left = rect.left - width - gap
    const fitsRight = right + width + gap <= clientWidth
    const fitsBeside = fitsRight || left >= gap
    const below = rect.bottom + gap
    const x = fitsBeside ? (fitsRight ? right : left) : rect.left
    const y = fitsBeside ? rect.top : (below + height + gap <= bottom ? below : rect.top - height - gap)
    dialog.style.setProperty("--note-x", `${Math.max(gap, Math.min(x, clientWidth - width - gap))}px`)
    dialog.style.setProperty("--note-y", `${Math.max(gap, Math.min(y, bottom - height - gap))}px`)
    dialog.setAttribute("data-anchored", "")
  }

  const showNote = () => {
    dialog.show()
    launcher.setAttribute("aria-expanded", "true")
    schedulePosition()
    comment.focus({ preventScroll: true })
  }
  const hideNote = () => {
    dialog.close()
    focusKey = null
    launcher.setAttribute("aria-expanded", "false")
    schedulePosition()
  }
  const resizeObserver = new ResizeObserver(schedulePosition)
  resizeObserver.observe(dialog)
  const controls = document.querySelector("#demo-stage-player")?.shadowRoot?.querySelector(".pane")
  if (controls) resizeObserver.observe(controls)
  const pageChanged = () => {
    if (page && pageKey(page) !== pageKey(currentPage())) {
      elementPicker.stop()
      pinsLayer.hidden = false
      void refresh()
    }
  }
  const documentObserver = new MutationObserver(records => {
    if (records.every(({ target }) => target === host || target.id === "demo-stage-player")) return
    elementPicker.invalidate()
    pageChanged()
    schedulePosition()
  })
  const anchorAttributes = [
    "id", "role", "aria-label", "aria-labelledby", "aria-hidden", "hidden", "inert", "for",
    "title", "alt", "value", "type", "href", "list", "multiple", "size", "data-testid", "class", "style", surfaceAttribute, anchorAttribute
  ].filter(Boolean)
  documentObserver.observe(document.documentElement, {
    childList: true, subtree: true, characterData: true, attributeFilter: anchorAttributes
  })
  window.addEventListener("resize", schedulePosition, { signal: events.signal })
  window.addEventListener("scroll", schedulePosition, { capture: true, signal: events.signal })

  const visibleComments = () => focusKey
    ? listed.filter(annotation => referenceKey(annotation.element) === focusKey)
    : listed

  const render = annotations => {
    find("details").hidden = annotations.length === 0
    find("summary").textContent = `Saved comments (${annotations.length})`
    find("ol").replaceChildren(...annotations.map(annotation => {
      const item = document.createElement("li")
      const time = document.createElement("time")
      time.dateTime = annotation.created_at
      time.textContent = new Date(annotation.created_at).toLocaleString(undefined, { dateStyle: "medium", timeStyle: "medium" })
      const body = document.createElement("p")
      body.textContent = annotation.comment
      item.append(time, body)
      if (annotation.element) {
        const button = document.createElement("button")
        button.type = "button"
        button.textContent = `Show element: ${annotation.element.label}`
        const details = document.createElement("details")
        const summary = document.createElement("summary")
        summary.textContent = "Element details"
        const targeting = document.createElement("div")
        targeting.className = "targeting"
        showTargeting(targeting, annotation.element)
        details.hidden = targeting.hidden
        details.append(summary, targeting)
        button.addEventListener("click", () => {
          if (elementPicker.reveal(annotation.element, hideNote)) return

          details.hidden = false
          details.open = true
          const problem = elementPicker.ambiguous(annotation.element) ? "duplicate" : "missing"
          showTargeting(targeting, annotation.element, problem)?.focus()
          schedulePosition()
        })
        item.append(button, details)
      }
      return item
    }))
  }

  const renderPins = annotations => {
    const groups = new Map()
    for (const annotation of annotations) {
      const reference = annotation.element
      if (!reference?.selector) continue
      const key = referenceKey(reference)
      const group = groups.get(key) || { annotations: [], element: reference }
      group.annotations.push(annotation)
      if (!Number.isFinite(group.element.x) && Number.isFinite(reference.x)) group.element = reference
      groups.set(key, group)
    }
    pinsLayer.replaceChildren(...[...groups.values()].map(group => {
      const count = group.annotations.length
      const pin = document.createElement("button")
      pin.type = "button"
      pin.className = "pin"
      pin.hidden = true
      pin.textContent = String(count)
      pin.setAttribute("aria-label", `${count} ${count === 1 ? "comment" : "comments"} on ${group.element.label}`)
      pin.title = group.element.label
      pinRefs.set(pin, group.element)
      pin.addEventListener("click", () => {
        focusKey = referenceKey(group.element)
        showReference(group.element)
        render(group.annotations)
        find("details").hidden = false
        find("details").open = true
        status.textContent = ""
        showNote()
      })
      return pin
    }))
    schedulePosition()
  }

  const refresh = async () => {
    restoreDraft()
    const requestedPage = page
    try {
      const comments = await call("list", requestedPage)
      if (page !== requestedPage) return
      listed = comments
      render(visibleComments())
      renderPins(listed)
      if (dialog.open) status.textContent = ""
    } catch {
      if (page !== requestedPage) return
      renderPins([])
      if (dialog.open) status.textContent = "Could not load comments. Reopen Annotations to try again."
    }
  }

  launcher.addEventListener("click", async () => {
    if (dialog.open) {
      hideNote()
      return
    }
    focusKey = null
    find("details").hidden = true
    find("details").open = false
    showNote()
    status.textContent = "Loading comments…"
    await refresh()
  })

  comment.addEventListener("input", storeDraft)
  const dismiss = () => {
    hideNote()
    launcher.focus()
  }
  find("[data-close]").addEventListener("click", dismiss)
  dialog.addEventListener("keydown", event => {
    if (event.key !== "Escape") return
    event.preventDefault()
    event.stopPropagation()
    dismiss()
  })
  find("[data-clear]").addEventListener("click", () => {
    showReference(null)
    storeDraft()
  })
  find("[data-select]").addEventListener("click", () => {
    hideNote()
    pinsLayer.hidden = true
    elementPicker.start()
  })

  find("form").addEventListener("submit", async event => {
    event.preventDefault()
    if (save.disabled) return
    if (!comment.value.trim()) {
      status.textContent = "Enter a comment."
      comment.focus()
      return
    }
    save.disabled = true
    status.textContent = "Saving comment…"
    const savedPage = page
    const draft = { ...savedPage, comment: comment.value, element: selected }
    try {
      if (!(await call("save", draft))) throw new Error("Comment was not saved")
      if (page !== savedPage) return
      if (comment.value === draft.comment && selected === draft.element) {
        comment.value = ""
        showReference(null)
        storeDraft()
      }
      status.textContent = "Comment saved."
      focusKey = referenceKey(draft.element) || null
      try {
        const comments = await call("list", savedPage)
        if (page !== savedPage) return
        listed = comments
        render(visibleComments())
        renderPins(listed)
        if (focusKey) find("details").open = true
      } catch {
        status.textContent = "Comment saved. Reopen Annotations to reload comments."
      }
    } catch {
      status.textContent = "Could not save the comment. Try again."
    } finally {
      save.disabled = false
    }
  })

  window[mounted] = () => {
    elementPicker.stop()
    resizeObserver.disconnect()
    documentObserver.disconnect()
    cancelAnimationFrame(positionFrame)
    events.abort()
    host.remove()
    delete window[mounted]
  }
  document.addEventListener("turbo:before-render", () => {
    if (dialog.open) hideNote()
    elementPicker.stop()
    pinsLayer.hidden = false
  }, { signal: events.signal })
  document.addEventListener("turbo:load", pageChanged, { signal: events.signal })
  window.addEventListener("popstate", pageChanged, { signal: events.signal })
  window.navigation?.addEventListener("currententrychange", pageChanged, { signal: events.signal })
  void refresh()
}
