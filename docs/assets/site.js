/* 刷题匠 PaperDrill · 介绍站交互
   零依赖、无追踪：仅负责移动导航、滚动显现与可用键盘操作的无障碍标签页。 */
(() => {
  'use strict';

  const doc = document;
  const root = doc.documentElement;
  const reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)');
  const header = doc.querySelector('.site-header');
  const navToggle = doc.querySelector('.nav-toggle');
  const nav = doc.getElementById('primary-nav');

  /* ---------- 顶部栏滚动态 ---------- */
  const syncHeader = () => {
    if (header) header.classList.toggle('is-scrolled', window.scrollY > 12);
  };
  syncHeader();
  window.addEventListener('scroll', syncHeader, { passive: true });

  /* ---------- 移动端导航 ---------- */
  const closeNav = ({ returnFocus = false } = {}) => {
    if (!header || !navToggle) return;
    header.classList.remove('nav-open');
    navToggle.setAttribute('aria-expanded', 'false');
    navToggle.setAttribute('aria-label', '打开导航菜单');
    if (returnFocus) navToggle.focus();
  };

  if (header && navToggle && nav) {
    navToggle.addEventListener('click', () => {
      const opening = !header.classList.contains('nav-open');
      header.classList.toggle('nav-open', opening);
      navToggle.setAttribute('aria-expanded', String(opening));
      navToggle.setAttribute('aria-label', opening ? '关闭导航菜单' : '打开导航菜单');
    });

    nav.querySelectorAll('a').forEach((link) => {
      link.addEventListener('click', () => closeNav());
    });

    doc.addEventListener('keydown', (event) => {
      if (event.key === 'Escape' && header.classList.contains('nav-open')) {
        closeNav({ returnFocus: true });
      }
    });

    doc.addEventListener('click', (event) => {
      if (header.classList.contains('nav-open') && !header.contains(event.target)) closeNav();
    });

    let wasMobile = window.innerWidth <= 980;
    window.addEventListener('resize', () => {
      const isMobile = window.innerWidth <= 980;
      if (wasMobile !== isMobile) {
        if (!isMobile) closeNav();
        wasMobile = isMobile;
      }
    }, { passive: true });
  }

  /* ---------- 无障碍标签页（界面预览 / 题库格式） ---------- */
  doc.querySelectorAll('[data-tabs]').forEach((group) => {
    const tabs = Array.from(group.querySelectorAll('[role="tab"]'));
    const panels = Array.from(group.querySelectorAll('[role="tabpanel"]'));
    const tablist = group.querySelector('[role="tablist"]');
    if (!tabs.length || !panels.length) return;

    const activate = (tab, { focus = false } = {}) => {
      if (!tab) return;
      const panelId = tab.getAttribute('aria-controls');

      tabs.forEach((item) => {
        const selected = item === tab;
        item.setAttribute('aria-selected', selected ? 'true' : 'false');
        item.tabIndex = selected ? 0 : -1;
      });

      panels.forEach((panel) => {
        const selected = panel.id === panelId;
        if (!selected) {
          panel.hidden = true;
          panel.classList.remove('is-entering');
          return;
        }
        const wasHidden = panel.hidden;
        panel.hidden = false;
        if (wasHidden && !reduceMotion.matches) {
          panel.classList.remove('is-entering');
          // 读取一次布局，让同一个进入动画能够再次触发。
          void panel.offsetWidth;
          panel.classList.add('is-entering');
        }
      });

      if (focus) tab.focus();

      // 横向滚动的标签条上，让被选项始终完整露出。
      if (tablist && tablist.scrollWidth > tablist.clientWidth + 2) {
        tab.scrollIntoView({
          block: 'nearest',
          inline: 'nearest',
          behavior: reduceMotion.matches ? 'auto' : 'smooth',
        });
      }
    };

    tabs.forEach((tab, index) => {
      tab.addEventListener('click', () => activate(tab));
      tab.addEventListener('keydown', (event) => {
        let nextIndex = null;
        switch (event.key) {
          case 'ArrowRight':
          case 'ArrowDown':
            nextIndex = (index + 1) % tabs.length;
            break;
          case 'ArrowLeft':
          case 'ArrowUp':
            nextIndex = (index - 1 + tabs.length) % tabs.length;
            break;
          case 'Home':
            nextIndex = 0;
            break;
          case 'End':
            nextIndex = tabs.length - 1;
            break;
          default:
            return;
        }
        event.preventDefault();
        activate(tabs[nextIndex], { focus: true });
      });
    });

    panels.forEach((panel) => {
      panel.addEventListener('animationend', (event) => {
        if (event.target === panel) panel.classList.remove('is-entering');
      });
    });
  });

  /* ---------- 滚动显现 ---------- */
  const revealItems = Array.from(doc.querySelectorAll('.reveal'));
  if ('IntersectionObserver' in window && !reduceMotion.matches) {
    const observer = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        if (!entry.isIntersecting) return;
        entry.target.classList.add('is-visible');
        observer.unobserve(entry.target);
      });
    }, { rootMargin: '0px 0px -7% 0px', threshold: 0.06 });
    revealItems.forEach((item) => observer.observe(item));
  } else {
    revealItems.forEach((item) => item.classList.add('is-visible'));
  }

  /* ---------- 页面空闲时预热其余预览图，点开标签无需等待 ---------- */
  const warmLazyImages = () => {
    doc.querySelectorAll('img[loading="lazy"]').forEach((img) => {
      const preload = new Image();
      preload.src = img.src;
    });
  };
  if ('requestIdleCallback' in window) {
    window.requestIdleCallback(warmLazyImages, { timeout: 2800 });
  } else {
    window.setTimeout(warmLazyImages, 1400);
  }

  // 标记脚本运行正常，便于样式做渐进增强。
  root.classList.add('site-ready');
})();
