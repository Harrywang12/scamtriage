"""PyInstaller entry point for the bundled, fully local inference sidecar."""

from scam_triage_inference.server import main

if __name__ == "__main__":
    main()
