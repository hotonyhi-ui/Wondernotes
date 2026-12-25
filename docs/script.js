(function () {
  "use strict";

  const prefersReducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)");

  /* --------------------------------------------------------------------------
     1. Sticky header border on scroll
     -------------------------------------------------------------------------- */
  const header = document.getElementById("site-header");
  if (header) {
    const updateHeaderState = () => {
      header.classList.toggle("is-scrolled", window.scrollY > 10);
    };
    updateHeaderState();
    window.addEventListener("scroll", updateHeaderState, { passive: true });
  }

  /* --------------------------------------------------------------------------
     2. Accessible Tablist Helper (Showcase View Toggle + Summary Templates)
     -------------------------------------------------------------------------- */
  function initTablist(tabSelector, panelResolver) {
    const tabs = Array.from(document.querySelectorAll(tabSelector));
    if (!tabs.length) return;

    function activateTab(nextTab, moveFocus) {
      tabs.forEach((tab) => {
        const isSelected = tab === nextTab;
        tab.classList.toggle("is-active", isSelected);
        tab.setAttribute("aria-selected", String(isSelected));
        tab.tabIndex = isSelected ? 0 : -1;

        const panel = panelResolver(tab);
        if (panel) {
          panel.hidden = !isSelected;
          panel.classList.toggle("is-active", isSelected);
        }
      });

      if (moveFocus) {
        nextTab.focus();
      }
    }

    tabs.forEach((tab, index) => {
      const initialSelected = tab.getAttribute("aria-selected") === "true";
      tab.tabIndex = initialSelected ? 0 : -1;

      tab.addEventListener("click", () => {
        activateTab(tab, false);
      });

      tab.addEventListener("keydown", (event) => {
        let targetIndex = null;
        if (event.key === "ArrowRight" || event.key === "ArrowDown") {
          targetIndex = (index + 1) % tabs.length;
        } else if (event.key === "ArrowLeft" || event.key === "ArrowUp") {
          targetIndex = (index - 1 + tabs.length) % tabs.length;
        } else if (event.key === "Home") {
          targetIndex = 0;
        } else if (event.key === "End") {
          targetIndex = tabs.length - 1;
        }

        if (targetIndex !== null) {
          event.preventDefault();
          activateTab(tabs[targetIndex], true);
        }
      });
    });
  }

  initTablist(".seg-tab", (tab) => {
    const controls = tab.getAttribute("aria-controls");
    return controls ? document.getElementById(controls) : null;
  });

  initTablist(".tpl-tab", (tab) => {
    const controls = tab.getAttribute("aria-controls");
    return controls ? document.getElementById(controls) : null;
  });

  /* --------------------------------------------------------------------------
     3. 3-Step Sticky Scroll Story (IntersectionObserver + Clickable Pills)
     -------------------------------------------------------------------------- */
  const storySteps = Array.from(document.querySelectorAll(".story-step"));
  const storyVisuals = Array.from(document.querySelectorAll(".story-visual"));
  const stepPills = Array.from(document.querySelectorAll(".step-pill"));

  if (storySteps.length && storyVisuals.length) {
    let activeStepIndex = 0;

    function setActiveStep(index) {
      const clamped = Math.max(0, Math.min(index, storySteps.length - 1));
      if (clamped === activeStepIndex && storySteps[clamped].classList.contains("is-active")) {
        return;
      }
      activeStepIndex = clamped;

      storySteps.forEach((step, idx) => {
        step.classList.toggle("is-active", idx === clamped);
      });

      storyVisuals.forEach((visual, idx) => {
        visual.classList.toggle("is-active", idx === clamped);
      });

      stepPills.forEach((pill, idx) => {
        const isCurrent = idx === clamped;
        pill.classList.toggle("is-active", isCurrent);
        pill.setAttribute("aria-pressed", String(isCurrent));
      });
    }

    stepPills.forEach((pill) => {
      pill.addEventListener("click", () => {
        const targetIndex = Number(pill.getAttribute("data-target-step"));
        if (Number.isNaN(targetIndex) || !storySteps[targetIndex]) return;

        setActiveStep(targetIndex);
        storySteps[targetIndex].scrollIntoView({
          behavior: prefersReducedMotion.matches ? "auto" : "smooth",
          block: "center",
        });
      });
    });

    if ("IntersectionObserver" in window) {
      const visibilityRatios = new Map();

      const observer = new IntersectionObserver(
        (entries) => {
          entries.forEach((entry) => {
            const idx = Number(entry.target.getAttribute("data-step"));
            visibilityRatios.set(idx, entry.isIntersecting ? entry.intersectionRatio : 0);
          });

          let bestIndex = activeStepIndex;
          let bestRatio = 0;
          visibilityRatios.forEach((ratio, idx) => {
            if (ratio > bestRatio) {
              bestRatio = ratio;
              bestIndex = idx;
            }
          });

          if (bestRatio > 0) {
            setActiveStep(bestIndex);
          }
        },
        {
          root: null,
          rootMargin: "-25% 0px -35% 0px",
          threshold: [0, 0.2, 0.4, 0.6, 0.8, 1],
        }
      );

      storySteps.forEach((step) => observer.observe(step));
    }
  }

  /* --------------------------------------------------------------------------
     4. Zero-Shift Copy Button for Quarantine Command
     -------------------------------------------------------------------------- */
  const copyButton = document.getElementById("copy-quarantine-btn");
  const copyStatus = document.getElementById("copy-status");

  if (copyButton) {
    let resetTimer = null;

    function fallbackCopyText(text) {
      const textarea = document.createElement("textarea");
      textarea.value = text;
      textarea.setAttribute("readonly", "");
      textarea.style.position = "fixed";
      textarea.style.left = "-9999px";
      textarea.style.opacity = "0";
      document.body.appendChild(textarea);
      textarea.select();
      let copied = false;
      try {
        copied = document.execCommand("copy");
      } catch (_err) {
        copied = false;
      }
      document.body.removeChild(textarea);
      return copied;
    }

    function showCopiedFeedback() {
      copyButton.classList.add("is-copied");
      if (copyStatus) {
        copyStatus.textContent = "Command copied to clipboard.";
      }
      if (resetTimer) {
        window.clearTimeout(resetTimer);
      }
      resetTimer = window.setTimeout(() => {
        copyButton.classList.remove("is-copied");
        if (copyStatus) {
          copyStatus.textContent = "";
        }
      }, 2000);
    }

    copyButton.addEventListener("click", () => {
      const targetId = copyButton.getAttribute("data-copy-target");
      const targetEl = targetId ? document.getElementById(targetId) : null;
      const text = targetEl ? targetEl.textContent.trim() : "";
      if (!text) return;

      if (navigator.clipboard && typeof navigator.clipboard.writeText === "function") {
        navigator.clipboard
          .writeText(text)
          .then(showCopiedFeedback)
          .catch(() => {
            if (fallbackCopyText(text)) {
              showCopiedFeedback();
            }
          });
      } else if (fallbackCopyText(text)) {
        showCopiedFeedback();
      }
    });
  }

  /* --------------------------------------------------------------------------
     5. FAQ Accordion (Accessible + Smooth Height Animation)
     -------------------------------------------------------------------------- */
  const faqTriggers = Array.from(document.querySelectorAll(".faq-trigger"));

  faqTriggers.forEach((trigger) => {
    const panelId = trigger.getAttribute("aria-controls");
    const panel = panelId ? document.getElementById(panelId) : null;
    const item = trigger.closest(".faq-item");
    if (!panel || !item) return;

    let animTimeout = null;

    trigger.addEventListener("click", () => {
      const isExpanded = trigger.getAttribute("aria-expanded") === "true";
      const nextExpanded = !isExpanded;

      if (animTimeout) {
        window.clearTimeout(animTimeout);
        animTimeout = null;
      }

      trigger.setAttribute("aria-expanded", String(nextExpanded));
      item.classList.toggle("is-open", nextExpanded);

      if (prefersReducedMotion.matches) {
        panel.hidden = !nextExpanded;
        panel.style.height = "";
        panel.style.opacity = "";
        return;
      }

      if (nextExpanded) {
        panel.hidden = false;
        panel.style.height = "0px";
        panel.style.opacity = "0";
        const targetHeight = panel.scrollHeight;
        window.requestAnimationFrame(() => {
          panel.style.height = targetHeight + "px";
          panel.style.opacity = "1";
        });
        animTimeout = window.setTimeout(() => {
          panel.style.height = "";
          panel.style.opacity = "";
        }, 260);
      } else {
        panel.style.height = panel.scrollHeight + "px";
        panel.style.opacity = "1";
        void panel.offsetHeight;
        panel.style.height = "0px";
        panel.style.opacity = "0";
        animTimeout = window.setTimeout(() => {
          panel.hidden = true;
          panel.style.height = "";
          panel.style.opacity = "";
        }, 260);
      }
    });
  });
})();
