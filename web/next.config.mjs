/** @type {import('next').NextConfig} */
const nextConfig = {
  reactStrictMode: true,
  async redirects() {
    return [
      {
        source: "/security",
        destination: "https://github.com/GranaryApp/Granary/blob/main/SECURITY.md",
        permanent: false,
      },
    ];
  },
  webpack: (config) => {
    // Optional dependencies pulled in by WalletConnect that are not needed in the browser.
    config.externals.push("pino-pretty", "lokijs", "encoding");
    return config;
  },
};

export default nextConfig;
