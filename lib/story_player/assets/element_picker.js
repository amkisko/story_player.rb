(host, picker, highlight, signal, anchorAttribute, accessibility, onSelection) => {
  let highlightTimer
  let semanticMatches = new WeakMap()
  const positionKeys = new WeakMap()
  const selectedPositions = new Map()

  const mark = element => {
    clearTimeout(highlightTimer)
    highlight.hidden = !element
    if (!element) return
    const { x, y, width, height } = element.getBoundingClientRect()
    Object.assign(highlight.style, { left: `${x}px`, top: `${y}px`, width: `${width}px`, height: `${height}px` })
  }

  const label = element => {
    const labelledBy = element.getAttribute("aria-labelledby")?.split(/\s+/)
      .map(id => document.getElementById(id)?.textContent).join(" ").trim()
    const name = labelledBy || element.getAttribute("aria-label") || element.labels?.[0]?.textContent ||
      element.getAttribute("alt") || element.textContent || ""
    return name.replace(/\s+/g, " ").trim().slice(0, 160) || element.localName
  }

  const selectorFor = element => {
    const root = element.getRootNode()
    const path = []
    for (let node = root instanceof ShadowRoot ? root.host : element; node; node = node.parentElement) {
      if (node === document.documentElement) return { selector: ["html", ...path].join(" > "), stable: false }
      const testId = node.getAttribute("data-testid")
      const anchorValue = anchorAttribute && node.getAttribute(anchorAttribute)
      const anchors = [
        testId && `[data-testid=${CSS.escape(testId)}]`,
        anchorValue && `[${anchorAttribute}=${CSS.escape(anchorValue)}]`,
        node.id && !/[a-f\d]{8}-[a-f\d]{4}-[a-f\d]{4}-[a-f\d]{4}-[a-f\d]{12}/i.test(node.id) && `#${CSS.escape(node.id)}`,
      ]
      const unique = anchors.find(anchor => anchor && document.querySelectorAll(anchor).length === 1)
      if (unique) return { selector: [unique, ...path].join(" > "), stable: path.length === 0 && !(root instanceof ShadowRoot) }
      if (!node.parentElement) return { selector: ["html", ...path].join(" > "), stable: false }
      const siblings = Array.from(node.parentElement.children).filter(sibling => sibling.localName === node.localName)
      path.unshift(`${CSS.escape(node.localName)}:nth-of-type(${siblings.indexOf(node) + 1})`)
    }
  }

  const findElement = selector => {
    try {
      const matches = document.querySelectorAll(selector)
      if (matches.length === 1) return matches[0]
    } catch {
      // A locator edited in the Markdown file might no longer be valid.
    }
  }

  const offsetIn = (element, event) => {
    if (!(event && Number.isFinite(event.clientX) && Number.isFinite(event.clientY))) {
      return { x: 0.5, y: 0.5 }
    }
    const rect = element.getBoundingClientRect()
    const width = Math.max(rect.width, 1)
    const height = Math.max(rect.height, 1)
    return {
      x: Math.min(1, Math.max(0, (event.clientX - rect.left) / width)),
      y: Math.min(1, Math.max(0, (event.clientY - rect.top) / height)),
    }
  }

  const start = () => {
    picker.hidden = false
    picker.querySelector("button").focus()
  }

  const stop = () => {
    picker.hidden = true
    mark(null)
  }

  const rememberPosition = element => {
    let key = positionKeys.get(element)
    if (!key) {
      key = Array.from(crypto.getRandomValues(new Uint8Array(12)), value => value.toString(16).padStart(2, "0")).join("")
      positionKeys.set(element, key)
    }
    selectedPositions.set(key, new WeakRef(element))
    return key
  }

  const referenceFor = (element, event) => {
    const { selector, stable } = selectorFor(element)
    const path = accessibility.path(element)
    const { role, name } = path.at(-1)
    const matches = stable ? [] : accessibility.matching(path)
    const strategy = stable ? "identifier" : (matches.length === 1 && matches[0] === element ? "semantic" : "position")
    const hints = []
    if (element.closest("[aria-hidden=true]")) hints.push("hidden")
    if (accessibility.controls.has(role) && !name) hints.push("name")
    if (role === "generic" && (element.onclick || element.hasAttribute("onclick"))) hints.push("native")
    if (matches.length > 1) hints.push("duplicate")
    if (strategy === "position") hints.push("identifier")

    const metadata = { path, strategy, hints }
    if (strategy === "position") metadata.key = rememberPosition(element)
    const targetLabel = name || (accessibility.controls.has(role) ? role : label(element))
    return { selector, label: targetLabel, accessibility: metadata, ...offsetIn(element, event) }
  }

  const finish = (element, event) => {
    stop()
    if (!element) return onSelection(null)
    onSelection(referenceFor(element, event))
  }

  const isDemoControl = event => event.composedPath().some(element => element === host || element.id === "demo-stage-player")

  const interactiveHit = "button, a[href], summary, input, select, textarea, [role=button], [role=link], [role=checkbox], [role=switch], [role=tab]"

  const candidate = event => {
    if (isDemoControl(event)) return
    const elements = event.composedPath().filter(node =>
      node instanceof Element && node !== document.documentElement && node !== document.body
    )
    for (const node of elements) {
      if (node.matches(interactiveHit)) return node
      if (node.localName === "label" && node.control instanceof Element) return node.control
    }
    return elements[0] && accessibility.target(elements[0])
  }

  picker.querySelector("button").addEventListener("click", () => finish())
  const capture = { capture: true, signal }
  for (const name of ["pointerover", "focusin"]) {
    document.addEventListener(name, event => {
      if (!picker.hidden) mark(candidate(event))
    }, capture)
  }

  for (const name of ["pointerdown", "pointerup", "click"]) {
    window.addEventListener(name, event => {
      if (picker.hidden || isDemoControl(event)) return
      event.preventDefault()
      event.stopImmediatePropagation()
      if (name === "click") {
        const element = candidate(event)
        if (element) finish(element, event)
      }
    }, capture)
  }

  window.addEventListener("keydown", event => {
    if (picker.hidden) return
    const element = candidate(event)
    if (event.key !== "Escape" && (event.key !== "Enter" || !element)) return
    event.preventDefault()
    event.stopImmediatePropagation()
    finish(event.key === "Escape" ? null : element)
  }, capture)

  const resolve = reference => {
    const element = findElement(reference.selector)
    if (element && label(element) === reference.label && element.getClientRects().length) return element
  }

  const locateLegacy = reference => {
    const exact = resolve(reference)
    if (exact) return exact
    if (reference.selector.includes(" > ")) return
    const element = findElement(reference.selector)
    if (element?.getClientRects().length) return element
  }

  const matchingPath = reference => {
    if (!semanticMatches.has(reference)) {
      semanticMatches.set(reference, accessibility.matching(reference.accessibility.path))
    }
    return semanticMatches.get(reference)
  }

  const locate = reference => {
    const anchor = reference.accessibility
    if (!anchor) return locateLegacy(reference)

    let element
    if (anchor.strategy === "identifier") {
      element = findElement(reference.selector)
    } else if (anchor.strategy === "position") {
      element = selectedPositions.get(anchor.key)?.deref()
    } else if (anchor.strategy === "semantic") {
      const matches = matchingPath(reference)
      if (matches.length === 1) element = matches[0]
    }

    if (element?.isConnected && element.getClientRects().length && getComputedStyle(element).visibility === "visible") return element
  }

  const invalidate = () => {
    semanticMatches = new WeakMap()
    accessibility.invalidate()
    for (const [key, element] of selectedPositions) {
      if (!element.deref()?.isConnected) selectedPositions.delete(key)
    }
  }

  const reveal = (reference, closeDialog) => {
    const element = locate(reference)
    if (!element) return false

    closeDialog()
    element.scrollIntoView({ block: "center", inline: "nearest" })
    if (element instanceof HTMLElement && element.tabIndex < 0 && !element.hasAttribute("tabindex")) {
      element.tabIndex = -1
      element.addEventListener("blur", () => element.removeAttribute("tabindex"), { once: true })
    }
    element.focus?.({ preventScroll: true })
    mark(element)
    highlightTimer = setTimeout(() => mark(null), 2000)
    return true
  }

  const ambiguous = reference => reference.accessibility?.strategy === "semantic" && matchingPath(reference).length > 1

  return { start, stop, locate, reveal, invalidate, ambiguous }
}
