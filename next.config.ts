import type { NextConfig } from "next";

const config: NextConfig = {
  turbopack: { root: __dirname },
  async headers() {
    return [{
      source: "/:path*",
      headers: [
        { key: "X-Content-Type-Options", value: "nosniff" },
        { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
        // The desk runs in a frame of this same site. No other site may frame it and trick people into clicking.
        { key: "Content-Security-Policy", value: "frame-ancestors 'self'" },
      ],
    }];
  },
};
export default config;
