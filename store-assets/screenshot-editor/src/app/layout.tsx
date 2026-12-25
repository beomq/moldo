import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "Moldo Store Screenshot Editor",
  description: "Design and export Moldo App Store and Google Play screenshots.",
};

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="ko">
      <body>{children}</body>
    </html>
  );
}
