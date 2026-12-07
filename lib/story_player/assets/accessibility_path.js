() => {
  const hidden = "[hidden], [aria-hidden=true], [inert]"
  const controls = new Set([
    "button", "checkbox", "combobox", "link", "listbox", "menuitem", "menuitemcheckbox",
    "menuitemradio", "radio", "searchbox", "slider", "spinbutton", "switch", "tab", "textbox"
  ])
  const landmarks = new Set([
    "banner", "complementary", "contentinfo", "dialog", "form", "group", "main", "navigation",
    "region", "search", "table"
  ])
  const namedByContents = new Set([
    "button", "cell", "checkbox", "columnheader", "gridcell", "heading", "link", "menuitem",
    "menuitemcheckbox", "menuitemradio", "option", "radio", "rowheader", "switch", "tab", "treeitem"
  ])
  const shells = new Set(["html", "body"])
  const interactiveSelector = [
    "button", "a[href]", "summary", "input", "select", "textarea",
    "[role=button]", "[role=link]", "[role=checkbox]", "[role=switch]", "[role=tab]"
  ].join(", ")
  const preferredSelector = [
    "[data-testid]", "[aria-label]", "[aria-labelledby]",
    "[role=gridcell]", "[role=cell]", "[role=columnheader]", "[role=rowheader]",
    "[role=menuitem]", "[role=option]"
  ].join(", ")
  const nativeRoles = {
    aside: "complementary", button: "button", details: "group", dialog: "dialog", fieldset: "group",
    h1: "heading", h2: "heading", h3: "heading", h4: "heading", h5: "heading", h6: "heading",
    img: "img", main: "main", nav: "navigation", option: "option", p: "paragraph",
    search: "search", summary: "button", table: "table", textarea: "textbox"
  }
  const inputRoles = {
    button: "button", checkbox: "checkbox", image: "button", number: "spinbutton", radio: "radio",
    range: "slider", reset: "button", search: "searchbox", submit: "button"
  }
  const possibleTargets = [...Object.keys(nativeRoles), "a[href]", "area[href]", "form", "section",
    "header", "footer", "input", "select", "[role]"].join(", ")
  const knownRoles = new Set([...controls, ...landmarks, ...Object.values(nativeRoles),
    "alert", "alertdialog", "article", "cell", "columnheader", "grid", "gridcell", "list", "listitem",
    "log", "menu", "menubar", "meter", "progressbar", "row", "rowgroup", "rowheader", "status",
    "tabpanel", "toolbar", "tree", "treegrid", "treeitem"
  ])
  let roleIndex
  const namesByRole = new Map()
  const semanticText = value => (value || "").replace(/\s+/g, " ").trim().slice(0, 160)

  function text(element, includeHidden = false) {
    const walker = document.createTreeWalker(element, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT, {
      acceptNode(node) {
        if (node.nodeType === Node.TEXT_NODE) return NodeFilter.FILTER_ACCEPT
        if (!includeHidden && node.matches(hidden)) return NodeFilter.FILTER_REJECT
        if (node.matches("img, svg, slot")) return NodeFilter.FILTER_ACCEPT
        if (node.matches("input, select, textarea, script, style, template")) return NodeFilter.FILTER_REJECT
        return NodeFilter.FILTER_SKIP
      }
    })
    let value = ""
    for (let node = walker.nextNode(); node && value.length < 320; node = walker.nextNode()) {
      if (node.parentElement?.closest("svg") && node.localName !== "svg") continue
      if (node.nodeType === Node.TEXT_NODE) value += node.nodeValue
      else if (node instanceof HTMLSlotElement) {
        for (const assigned of node.assignedNodes({ flatten: true })) {
          if (assigned.nodeType === Node.TEXT_NODE) value += assigned.nodeValue
          else if (assigned instanceof Element) value += text(assigned, includeHidden)
        }
      } else {
        value += node.getAttribute("alt") || node.getAttribute("aria-label") || node.querySelector("title")?.textContent || ""
      }
    }
    return semanticText(value)
  }

  function authoredName(element) {
    const references = element.getAttribute("aria-labelledby")?.trim().split(/\s+/).slice(0, 8) || []
    const referencedName = references.map(id => {
      const reference = element.getRootNode().getElementById?.(id)
      if (reference) return semanticText(reference.getAttribute("aria-label")) || text(reference, true)
      return ""
    }).join(" ")
    return semanticText(referencedName) || semanticText(element.getAttribute("aria-label"))
  }

  function role(element) {
    const explicit = element.getAttribute("role")?.trim().split(/\s+/)
      .find(value => knownRoles.has(value) || ["none", "presentation", "generic"].includes(value))
    if (["none", "presentation", "generic"].includes(explicit)) return "generic"
    if (explicit) return explicit

    switch (element.localName) {
      case "a": case "area": return element.hasAttribute("href") ? "link" : "generic"
      case "form": case "section": {
        const named = authoredName(element) || element.getAttribute("title")
        if (named) return element.localName === "form" ? "form" : "region"
        return "generic"
      }
      case "header": case "footer": {
        if (element.parentElement?.closest("article, aside, main, nav, section")) return "generic"
        return element.localName === "header" ? "banner" : "contentinfo"
      }
      case "input":
        if (["hidden", "password", "file", "color", "date", "time", "datetime-local", "month", "week"].includes(element.type)) return "generic"
        if (element.list && ["email", "search", "tel", "text", "url"].includes(element.type)) return "combobox"
        return inputRoles[element.type] || "textbox"
      case "select": return element.multiple || element.size > 1 ? "listbox" : "combobox"
      default: return nativeRoles[element.localName] || "generic"
    }
  }

  function ascend(node) {
    if (!(node instanceof Element)) return
    if (node.parentElement) return node.parentElement
    const root = node.getRootNode()
    return root instanceof ShadowRoot ? root.host : undefined
  }

  function compact(element) {
    if (shells.has(element.localName) || landmarks.has(role(element))) return false
    const { width, height } = element.getBoundingClientRect()
    return width > 0 && height > 0 && width <= 640 && height <= 160
  }

  function name(element, elementRole) {
    if (["generic", "paragraph"].includes(elementRole)) {
      if (shells.has(element.localName) || landmarks.has(elementRole)) return ""
      const authored = authoredName(element)
      if (authored) return authored
      const titled = semanticText(element.getAttribute("title"))
      if (titled) return titled
      const contents = text(element)
      return contents && contents.length <= 120 ? contents : ""
    }
    const authored = authoredName(element)
    if (authored) return authored
    const labels = [...(element.labels || [])].map(label => text(label)).join(" ")
    if (labels.trim()) return semanticText(labels)
    if (element.localName === "img" || element.type === "image") {
      return semanticText(element.getAttribute("alt") || element.getAttribute("title"))
    }
    if (element.localName === "input" && ["button", "submit", "reset"].includes(element.type)) {
      return semanticText(element.getAttribute("value") || ({submit: "Submit", reset: "Reset"})[element.type])
    }
    if (["fieldset", "table"].includes(element.localName)) {
      const caption = element.querySelector(":scope > legend, :scope > caption")
      if (caption) return text(caption)
    }
    const contents = namedByContents.has(elementRole) ? text(element) : ""
    return contents || semanticText(element.getAttribute("title"))
  }

  function target(start) {
    if (!(start instanceof Element) || shells.has(start.localName)) return
    const interactive = start.closest(interactiveSelector)
    if (interactive) return interactive
    const labeled = start.closest("label")?.control
    if (labeled instanceof Element) return labeled
    const preferred = start.closest(preferredSelector)
    if (preferred && !landmarks.has(role(preferred))) return preferred
    for (let node = start; node && !shells.has(node.localName); node = ascend(node)) {
      if (landmarks.has(role(node))) break
      if (compact(node) && name(node, role(node))) return node
    }
    return start
  }

  function path(element, elementRole = role(element), elementName = name(element, elementRole)) {
    const trail = [{ role: elementRole, name: elementName }]
    for (let node = ascend(element); node && trail.length < 8; node = ascend(node)) {
      const ancestorRole = role(node)
      if (!landmarks.has(ancestorRole)) continue
      const ancestorName = name(node, ancestorRole)
      if (ancestorName || ["main", "navigation", "dialog"].includes(ancestorRole)) {
        trail.unshift({ role: ancestorRole, name: ancestorName })
      }
    }
    return trail
  }

  function candidates(elementRole, elementName) {
    if (!roleIndex) {
      roleIndex = new Map()
      for (const element of document.querySelectorAll(possibleTargets)) {
        const candidateRole = role(element)
        if (!roleIndex.has(candidateRole)) roleIndex.set(candidateRole, [])
        roleIndex.get(candidateRole).push(element)
      }
    }
    if (!namesByRole.has(elementRole)) {
      const names = new Map()
      for (const element of roleIndex.get(elementRole) || []) {
        if (element.closest(hidden)) continue
        const label = name(element, elementRole)
        if (!label) continue
        if (!names.has(label)) names.set(label, [])
        names.get(label).push(element)
      }
      namesByRole.set(elementRole, names)
    }
    return namesByRole.get(elementRole).get(elementName) || []
  }

  function matching(targetPath) {
    const last = Array.isArray(targetPath) && targetPath.at(-1)
    if (!last?.name || last.role === "generic") return []
    const matches = []
    for (const candidate of candidates(last.role, last.name)) {
      const trail = path(candidate, last.role, last.name)
      if (trail.length !== targetPath.length || !trail.every((segment, index) =>
        segment.role === targetPath[index]?.role && segment.name === targetPath[index]?.name)) continue
      if (!candidate.getClientRects().length || getComputedStyle(candidate).visibility !== "visible") continue
      matches.push(candidate)
      if (matches.length === 2) break
    }
    return matches
  }

  const invalidate = () => {
    roleIndex = undefined
    namesByRole.clear()
  }

  return { controls, matching, path, invalidate, target }
}
