# Contributing to Netifi Installer

Thank you for your interest in contributing.

## Guidelines

- All scripts must be POSIX-compatible bash
- Test on Ubuntu 22.04 LTS and Ubuntu 24.04 LTS before submitting
- Do not embed credentials or hardcoded URLs
- The installer must be idempotent — running it twice should not break anything
- Changes to systemd unit files must be tested for correctness

## Reporting Issues

Please use GitHub Issues. Include:
- OS version (`lsb_release -a`)
- Full error output
- Steps to reproduce

## License

By contributing, you agree that your contributions will be licensed under the MIT License.
