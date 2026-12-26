import { afterEach, describe, expect, it, vi } from "vitest";
import { routeAnimationsEnd, routeDirection, routeMotionApplies } from "./routeMotion";

describe("route motion", () => {
  it("treats browser Back and moves up the tree as Back, everything else as forward", () => {
    expect(routeDirection("/movies", "/movies/abc", "PUSH")).toBe("forward");
    expect(routeDirection("/movies/abc", "/movies", "PUSH")).toBe("back");
    expect(routeDirection("/movies/abc", "/", "PUSH")).toBe("forward");
    expect(routeDirection("/series", "/movies", "PUSH")).toBe("forward");
    expect(routeDirection("/movies", "/", "POP")).toBe("back");
  });

  it("does not animate settings panels, the player or an unchanged path", () => {
    expect(routeMotionApplies("/settings/player", "/settings/language")).toBe(false);
    expect(routeMotionApplies("/movies", "/player/x")).toBe(false);
    expect(routeMotionApplies("/player/x", "/movies")).toBe(false);
    expect(routeMotionApplies("/movies", "/movies")).toBe(false);
    expect(routeMotionApplies("/", "/settings")).toBe(true);
    expect(routeMotionApplies("/settings", "/")).toBe(true);
  });
});

describe("the end of a route transition", () => {
  afterEach(() => vi.unstubAllGlobals());

  it("waits for a transition that started late, and ignores other animations", async () => {
    let finish = () => {};
    const late = { animationName: "route-enter-back-a", playState: "running", finished: new Promise<void>((resolve) => { finish = resolve; }) };
    const spinner = { animationName: "spin", playState: "running", finished: new Promise(() => {}) };
    let animations: unknown[] = [late, spinner];
    vi.stubGlobal("document", { getAnimations: () => animations });

    let ended = false;
    const end = routeAnimationsEnd().then(() => { ended = true; });
    await new Promise((resolve) => setTimeout(resolve, 0));
    expect(ended).toBe(false);

    animations = [spinner];
    finish();
    await end;
    expect(ended).toBe(true);
  });

  it("does not wait for content that mounts during the transition", async () => {
    let finish = () => {};
    const first = { animationName: "route-enter-forward-a", playState: "running", finished: new Promise<void>((resolve) => { finish = resolve; }) };
    const swapped = { animationName: "route-enter-forward-a", playState: "running", finished: new Promise(() => {}) };
    let animations: unknown[] = [first];
    vi.stubGlobal("document", { getAnimations: () => animations });

    const end = routeAnimationsEnd();
    animations = [swapped];
    finish();
    await expect(end).resolves.toBeUndefined();
  });

  it("ends at once where the browser cannot list animations", async () => {
    vi.stubGlobal("document", {});
    await expect(routeAnimationsEnd()).resolves.toBeUndefined();
  });
});
