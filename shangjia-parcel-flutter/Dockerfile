# Verification image for the Nanhe parcel desk task package.
#
# This Dockerfile targets the executable verifier scope: Flutter unit/widget
# tests (Dart 3.5.4 / Flutter 3.24.5), the zero-dependency Node mock API and
# the Python replay/oracle. It does NOT install the Android SDK, Gradle, an
# APK build or an API 35 emulator; those were not executed on the authoring
# host and are explicitly outside the delivered evidence.
FROM ghcr.io/cirruslabs/flutter:3.24.5

USER root
RUN apt-get update \
    && apt-get install -y --no-install-recommends python3 nodejs npm ca-certificates git \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /task
COPY . /task

ENV FLUTTER_SUPPRESS_ANALYTICS=true
CMD ["bash", "scripts/verify.sh"]
