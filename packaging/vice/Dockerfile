FROM debian:trixie-slim AS deps
RUN dpkg --add-architecture armhf && apt-get update && \
    apt-get install -y --no-install-recommends ca-certificates curl build-essential crossbuild-essential-armhf \
    bison flex file dos2unix texinfo xa65 pkgconf pkgconf:armhf libsdl2-image-dev:armhf \
    libasound2-dev:armhf libevdev-dev:armhf libstdc++6:armhf && rm -rf /var/lib/apt/lists/*
WORKDIR /src
RUN curl --retry 3 -fsSL https://downloads.sourceforge.net/project/vice-emu/releases/vice-3.11.tar.gz -o vice.tar.gz && \
    echo 'e1a01e74b277e651b18a15a51d9a9c635bc976ce76ce678ca0009a1739250c96  vice.tar.gz' | sha256sum -c - && \
    tar xf vice.tar.gz --strip-components=1 && touch src/c64/psiddrv.h
FROM deps AS build
ENV AR=arm-linux-gnueabihf-ar RANLIB=arm-linux-gnueabihf-ranlib CFLAGS="-O3 -flto=auto -mcpu=cortex-a8 -mfpu=neon -mfloat-abi=hard -marm" PKG_CONFIG=arm-linux-gnueabihf-pkg-config
RUN CXXFLAGS="$CFLAGS" ./configure --prefix=/usr --host=arm-linux-gnueabihf --build="$(dpkg-architecture -qDEB_BUILD_GNU_TYPE)" \
    --disable-arch --enable-sdl2ui --enable-x64 --disable-openmp --disable-cpuhistory \
    --disable-html-docs --disable-dependency-tracking --disable-realdevice --without-pulse \
    --without-libcurl --without-libusb --without-residfp --with-fastsid
RUN sed -i "s/^noinst_LIBRARIES = .*/noinst_LIBRARIES = libc64.a libc64stubs.a/" src/c64/Makefile
RUN patches=https://raw.githubusercontent.com/anarkiwi/revice/9ea96a5a8b56bfedbf7113a72814ac58a6db066b/integration/vice/patches/mon-input && \
    curl --retry 3 -fsSL "$patches/drive-cycle.patch" -o drive-cycle.patch && \
    curl --retry 3 -fsSL "$patches/rotation.patch" -o rotation.patch && \
    echo '23feae0f17bc709bfc6059cede1794b3c974fe535761694177b2bf0ec0f410e4  drive-cycle.patch' | sha256sum -c - && \
    echo '1ccee446e695ee7a32c22d2b6897b06e254036cbb61b9d39911efa5d89c1dc76  rotation.patch' | sha256sum -c - && \
    patch -F0 -p1 < drive-cycle.patch && patch -F0 -p1 < rotation.patch
RUN echo 'SUBDIRS := $(filter-out tools scpu64 c64dtv c128 vic20 pet plus4 cbm2 viciisc vdc crtc resid-dtv,$(SUBDIRS))' >> src/Makefile && make -C src bin_PROGRAMS= -j"$(nproc)"
COPY stats.patch ./
RUN patch -p1 < stats.patch && make -C src -j"$(nproc)" x64
COPY package control pocketchip-x64 ./
RUN sh package
FROM scratch
COPY --from=build /out/ /
