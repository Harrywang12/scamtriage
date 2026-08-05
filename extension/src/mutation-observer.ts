export const DEFAULT_MUTATION_DEBOUNCE_MS = 650;

const MEANINGFUL_ATTRIBUTES = new Set([
  "aria-hidden",
  "aria-live",
  "class",
  "hidden",
  "href",
  "role",
  "style",
  "title",
  "type",
]);

export function hasMeaningfulMutation(mutations: readonly MutationRecord[]): boolean {
  return mutations.some((mutation) => {
    const parent =
      mutation.target.nodeType === 1
        ? (mutation.target as Element)
        : mutation.target.parentElement;
    if (parent?.closest("script,style,noscript,template")) return false;
    if (mutation.type === "characterData") {
      return Boolean(mutation.target.textContent?.trim());
    }
    if (mutation.type === "attributes") {
      return mutation.attributeName !== null && MEANINGFUL_ATTRIBUTES.has(mutation.attributeName);
    }
    return mutation.addedNodes.length > 0 || mutation.removedNodes.length > 0;
  });
}

export class DebouncedMutationObserver {
  private observer?: MutationObserver;
  private timer?: ReturnType<typeof setTimeout>;

  constructor(
    private readonly callback: () => void,
    private readonly debounceMilliseconds = DEFAULT_MUTATION_DEBOUNCE_MS,
  ) {}

  start(target: Node): void {
    this.stop();
    const view = target.ownerDocument?.defaultView;
    if (!view) return;
    this.observer = new view.MutationObserver((mutations) => {
      if (!hasMeaningfulMutation(mutations)) return;
      if (this.timer) clearTimeout(this.timer);
      this.timer = setTimeout(() => {
        this.timer = undefined;
        this.callback();
      }, this.debounceMilliseconds);
    });
    this.observer.observe(target, {
      subtree: true,
      childList: true,
      characterData: true,
      attributes: true,
      attributeFilter: Array.from(MEANINGFUL_ATTRIBUTES),
    });
  }

  flush(): void {
    if (!this.timer) return;
    clearTimeout(this.timer);
    this.timer = undefined;
    this.callback();
  }

  stop(): void {
    this.observer?.disconnect();
    this.observer = undefined;
    if (this.timer) clearTimeout(this.timer);
    this.timer = undefined;
  }
}
