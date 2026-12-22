import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

describe("SignupPage server group persistence (mo-jwhqyu)", () => {
  const source = readFileSync(new URL("./Signup.tsx", import.meta.url), "utf8");

  it("never persists rememberGroup from the mount version-check effect", () => {
    const effectMatch = source.match(/useEffect\(\(\) => \{[\s\S]*?\}, \[[\s\S]*?\]\);/);
    expect(effectMatch).not.toBeNull();
    expect(effectMatch?.[0]).not.toContain("rememberGroup(");
  });

  it("only persists rememberGroup in handleSubmit after signup and login succeed", () => {
    const submitStart = source.indexOf("async function handleSubmit");
    expect(submitStart).toBeGreaterThan(-1);
    const submitBody = source.slice(submitStart);
    const signupIndex = submitBody.indexOf("await signupClient.signup(");
    const loginIndex = submitBody.indexOf("await login(");
    const rememberIndex = submitBody.indexOf("rememberGroup(");

    expect(signupIndex).toBeGreaterThan(-1);
    expect(loginIndex).toBeGreaterThan(signupIndex);
    expect(rememberIndex).toBeGreaterThan(loginIndex);
  });
});
