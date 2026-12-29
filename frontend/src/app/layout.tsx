import type { ReactNode } from "react";
import "./globals.css";

export const metadata = {
  title: "PerpDEX",
  description: "dYdX V4-style perpetual futures DEX on EVM L2"
};

export default function RootLayout({ children }: { children: ReactNode }) {
  return (
    <html lang="en">
      <body>{children}</body>
    </html>
  );
}
