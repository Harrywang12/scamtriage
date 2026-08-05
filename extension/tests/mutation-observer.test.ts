import { JSDOM } from "jsdom";
import { afterEach, describe, expect, it, vi } from "vitest";
import { DebouncedMutationObserver } from "../src/mutation-observer";

afterEach(() => {
  vi.useRealTimers();
});

describe("DebouncedMutationObserver", () => {
  it("coalesces meaningful DOM changes into one scan", async () => {
    vi.useFakeTimers();
    const document = new JSDOM("<main><p>Original</p></main>").window.document;
    const callback = vi.fn();
    const observer = new DebouncedMutationObserver(callback, 200);
    observer.start(document.documentElement);

    document.querySelector("p")!.textContent = "First update";
    document.querySelector("main")!.append(document.createElement("aside"));
    await Promise.resolve();

    expect(callback).not.toHaveBeenCalled();
    vi.advanceTimersByTime(199);
    expect(callback).not.toHaveBeenCalled();
    vi.advanceTimersByTime(1);
    expect(callback).toHaveBeenCalledTimes(1);
    observer.stop();
  });

  it("ignores mutations inside excluded script content", async () => {
    vi.useFakeTimers();
    const document = new JSDOM("<main>Message</main><script>one</script>").window.document;
    const callback = vi.fn();
    const observer = new DebouncedMutationObserver(callback, 100);
    observer.start(document.documentElement);

    document.querySelector("script")!.textContent = "two";
    await Promise.resolve();
    vi.advanceTimersByTime(100);

    expect(callback).not.toHaveBeenCalled();
    observer.stop();
  });
});
