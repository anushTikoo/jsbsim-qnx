const lesson = document.querySelector("#lesson");
const headings = [...lesson.querySelectorAll("h2")];
const menu = document.querySelector('nav[aria-label="Codelab sections"]');

function sectionLink(index, label) {
  const link = document.createElement("a");
  link.href = "#" + headings[index].id;
  link.textContent = label;
  return link;
}

const links = headings.map((heading, index) => {
  const link = sectionLink(index, heading.textContent);
  menu.append(link);
  return link;
});

const sections = headings.map((heading, index) => {
  const section = document.createElement("section");
  section.setAttribute("aria-labelledby", heading.id);
  heading.tabIndex = -1;
  heading.before(section);
  while (section.nextElementSibling && section.nextElementSibling !== headings[index + 1]) {
    section.append(section.nextElementSibling);
  }

  const actions = document.createElement("nav");
  actions.className = "lesson-actions";
  actions.setAttribute("aria-label", "Previous and next sections");
  if (index > 0) actions.append(sectionLink(index - 1, "← Previous"));
  if (index + 1 < headings.length) actions.append(sectionLink(index + 1, "Next →"));
  if (actions.childElementCount) section.append(actions);
  return section;
});

function showSection() {
  const target = document.getElementById(location.hash.slice(1));
  const selected = sections.findIndex(section => section.contains(target));
  const active = Math.max(0, selected);
  sections.forEach((section, index) => { section.hidden = active !== index; });
  links.forEach(link => link.removeAttribute("aria-current"));
  links[active].setAttribute("aria-current", "step");
  if (selected >= 0) {
    headings[active].focus({ preventScroll: true });
    headings[active].scrollIntoView();
  }
}

window.addEventListener("hashchange", showSection);
showSection();

if (navigator.clipboard) {
  lesson.querySelectorAll(".language-sh pre").forEach(block => {
    const actions = document.createElement("div");
    const status = document.createElement("span");
    const copy = document.createElement("button");
    actions.className = "command-actions";
    status.setAttribute("role", "status");
    copy.type = "button";
    copy.textContent = "Copy commands";
    copy.addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText(block.textContent.trim());
        status.textContent = "Copied";
      } catch {
        status.textContent = "Select the commands to copy them manually.";
      }
    });
    block.after(actions);
    actions.append(status, copy);
  });
}

const showReplay = document.createElement("button");
showReplay.type = "button";
showReplay.textContent = "Open replay in this lesson";
sections[0].querySelector("details").before(showReplay);
showReplay.addEventListener("click", () => {
  const replay = document.createElement("iframe");
  replay.src = "evidence/replay.html#timing-title";
  replay.title = "Interactive replay of recorded QNX experiments";
  showReplay.replaceWith(replay);
  replay.focus();
});
