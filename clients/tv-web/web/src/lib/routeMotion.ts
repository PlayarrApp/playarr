import { useEffect, useRef, useState } from "react";
import { useLocation, useNavigationType } from "react-router-dom";

/**
 * Route transition token for `.app-main[data-route-motion]` (owner ruling, 8 October 2026).
 *
 * `forward` rises into place, `back` is the reverse (it settles downwards). The `a`/`b` suffix flips on every change
 * so the same CSS animation restarts even when React reuses the page element (two routes served by one component).
 * Nothing animates on first paint, inside Settings (its panels swap under a standing list) or around the player.
 */
/** Matches the 220 ms in styles/page-layout.css. */
export const ROUTE_MOTION_MS = 220;

export type RouteMotion = `${"forward" | "back"}-${"a" | "b"}`;

export function routeDirection(
  from: string,
  to: string,
  navigationType: string
): "forward" | "back" {
  if (navigationType === "POP") return "back";
  // Up the tree (a detail page back to its list) is Back even when it is a plain navigate.
  return to !== "/" && from.startsWith(`${to}/`) ? "back" : "forward";
}

export function routeMotionApplies(from: string, to: string): boolean {
  if (from === to) return false;
  const settings = (path: string) => path === "/settings" || path.startsWith("/settings/");
  if (settings(from) && settings(to)) return false;
  const player = (path: string) => path.startsWith("/player/");
  return !player(from) && !player(to);
}

/**
 * Resolves when the route transitions that run now have ended. The animation starts at the first paint after the
 * navigation, which a slow TV reaches late: removing the token on a timer alone cancels the transition partway and the
 * page snaps into place. Content that mounts later is not waited for, or a skeleton swap would play the transition again.
 */
export async function routeAnimationsEnd(): Promise<void> {
  const running = (document.getAnimations?.() ?? []).filter(
    (animation) =>
      (animation as CSSAnimation).animationName?.startsWith("route-enter") && animation.playState === "running"
  );
  await Promise.allSettled(running.map((animation) => animation.finished));
}

export function useRouteMotion(): RouteMotion | undefined {
  const { pathname } = useLocation();
  const [expired, setExpired] = useState<number | null>(null);
  const navigationType = useNavigationType();
  const state = useRef<{ path: string; flip: boolean; motion: RouteMotion | undefined; id: number }>({
    path: pathname,
    flip: false,
    motion: undefined,
    id: 0,
  });
  if (state.current.path !== pathname) {
    const from = state.current.path;
    if (routeMotionApplies(from, pathname)) {
      const flip = !state.current.flip;
      state.current = {
        path: pathname,
        flip,
        motion: `${routeDirection(from, pathname, navigationType)}-${flip ? "a" : "b"}`,
        id: state.current.id + 1,
      };
    } else {
      state.current = { ...state.current, path: pathname };
    }
  }
  // The token only lives for the transition: a later skeleton-to-content swap must not replay it. It is numbered per
  // transition, not keyed to the location: a same-path replace (opening or closing a panel, a filter change) mints a new
  // location key and must not revive an expired token, and Back returns to an entry whose old key may have expired before.
  const id = state.current.id;
  useEffect(() => {
    let live = true;
    const timer = window.setTimeout(() => {
      void routeAnimationsEnd().then(() => {
        if (live) setExpired(id);
      });
    }, ROUTE_MOTION_MS + 80);
    return () => {
      live = false;
      window.clearTimeout(timer);
    };
  }, [id]);
  return expired === id ? undefined : state.current.motion;
}
