# Security Policy

## Supported Versions

Security and privacy fixes are applied to the latest release on the `main` branch.

| Version | Supported |
| --- | --- |
| `0.4.x` (`main`) | Yes |
| `< 0.4.0` | No |

## Privacy & Sandbox Posture

Kairos runs inside the macOS App Sandbox with Hardened Runtime enabled and declares zero tracking and zero collected user data in [`Kairos/PrivacyInfo.xcprivacy`](Kairos/PrivacyInfo.xcprivacy). Network access is limited to public HTTPS endpoints for weather and official GitHub release metadata.

## Reporting a Vulnerability

If you discover a security or privacy vulnerability in Kairos, please **do not** disclose it in a public issue.

Instead, report it privately using GitHub's **Security Advisories** feature on this repository:
- Go to **Security → Advisories → Report a vulnerability** at <https://github.com/JohnVIP/Kairos/security/advisories/new>.

Please include:
- A clear description of the issue and potential impact
- Steps to reproduce (and macOS / Xcode version if relevant)
- Any suggested fix or mitigation

We will acknowledge receipt as soon as possible and work with you on a coordinated fix.
