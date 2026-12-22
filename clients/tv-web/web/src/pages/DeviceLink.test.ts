import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { partitionDeviceLinkServers } from "./DeviceLink";

describe("partitionDeviceLinkServers (mo-1lzid9)", () => {
  const home = "https://home.example.com";
  const east = "https://east.example.com";
  const foreign = "https://foreign.example.com";

  it("classifies a foreign server in ?servers= as untrusted", () => {
    const result = partitionDeviceLinkServers([foreign], home, undefined);
    expect(result).toEqual({ trusted: [], untrusted: [foreign] });
  });

  it("keeps the current server trusted and excludes foreign servers in a mixed list", () => {
    const result = partitionDeviceLinkServers(
      ["https://home.example.com/", foreign],
      home,
      undefined
    );
    expect(result).toEqual({
      trusted: ["https://home.example.com/"],
      untrusted: [foreign],
    });
  });

  it("trusts peer-group members only when the remembered group contains the current server", () => {
    const validGroup = { servers: [{ url: home }, { url: east }] };
    expect(partitionDeviceLinkServers([east, foreign], home, validGroup)).toEqual({
      trusted: [east],
      untrusted: [foreign],
    });

    const foreignGroup = { servers: [{ url: foreign }, { url: east }] };
    expect(partitionDeviceLinkServers([east, foreign], home, foreignGroup)).toEqual({
      trusted: [],
      untrusted: [east, foreign],
    });
  });

  it("handles empty server lists cleanly", () => {
    expect(partitionDeviceLinkServers([], home, undefined)).toEqual({
      trusted: [],
      untrusted: [],
    });
  });
});

describe("DeviceLinkPage bearer-token isolation (mo-1lzid9)", () => {
  const source = readFileSync(new URL("./DeviceLink.tsx", import.meta.url), "utf8");

  it("authorizes only trusted servers and prompts sign-in for untrusted ones", () => {
    expect(source).toContain("partitionDeviceLinkServers(");
    expect(source).toContain("authorizeDeviceAcrossServers(serverPartition.trusted");
    expect(source).toContain("unknownServerNotice");
    expect(source).toContain("initialServerUrl: serverPartition.untrusted[0]");
  });
});
