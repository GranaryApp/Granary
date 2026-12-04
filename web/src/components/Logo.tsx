/** Granary mark: three silos rising left to right on a barn-red ground line. Original artwork. */
export function Logo({ size = 32, className }: { size?: number; className?: string }) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 512 512"
      fill="none"
      xmlns="http://www.w3.org/2000/svg"
      aria-hidden="true"
      className={className}
    >
      <rect width="512" height="512" rx="116" fill="#2A1D16"/>
      <path d="M115.0 283.0 A41.0 41.0 0 0 1 197.0 283.0 Z" fill="#E8C872"/>
      <rect x="115.0" y="295.0" width="82" height="97.0" rx="6" fill="#E8C872"/>
      <path d="M215.0 228.0 A41.0 41.0 0 0 1 297.0 228.0 Z" fill="#E8C872"/>
      <rect x="215.0" y="240.0" width="82" height="152.0" rx="6" fill="#E8C872"/>
      <path d="M315.0 173.0 A41.0 41.0 0 0 1 397.0 173.0 Z" fill="#E8C872"/>
      <rect x="315.0" y="185.0" width="82" height="207.0" rx="6" fill="#E8C872"/>
      <rect x="109.0" y="410" width="294.0" height="16" rx="8" fill="#A23E2F"/>
    </svg>
  );
}
