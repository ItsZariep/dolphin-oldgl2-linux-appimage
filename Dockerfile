FROM amd64/debian:wheezy

RUN printf '%s\n' \
	'deb http://archive.debian.org/debian wheezy main contrib non-free' \
	'deb http://archive.debian.org/debian-security wheezy/updates main contrib non-free' \
	> /etc/apt/sources.list \
&& echo 'Acquire::Check-Valid-Until "false";' > /etc/apt/apt.conf.d/99archive \
&& echo 'APT::Get::AllowUnauthenticated "true";' >> /etc/apt/apt.conf.d/99archive

# No libwxgtk-dev on purpose: Dolphin 3.5 wants wx >= 2.9.3 (wheezy has 2.8) and falls back
# to its bundled wxWidgets 2.9.4 sources, which build statically against GTK2.
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
	build-essential cmake pkg-config git ca-certificates file wget gettext perl imagemagick \
	gtk2-engines libgtk2.0-dev libglib2.0-dev libpango1.0-dev libcairo2-dev libgdk-pixbuf2.0-dev \
	nvidia-cg-toolkit libglew-dev libgl1-mesa-dev libglu1-mesa-dev \
	libasound2-dev libpulse-dev libopenal-dev libao-dev portaudio19-dev \
	libbluetooth-dev libsdl1.2-dev libsoil-dev liblzo2-dev \
	libjpeg-dev libpng12-dev libbz2-dev zlib1g-dev \
	libx11-dev libxext-dev libxrandr-dev libxxf86vm-dev \
&& rm -rf /var/lib/apt/lists/*

ARG DOLPHIN_REF=tags/3.5
ENV DOLPHIN_REF=${DOLPHIN_REF}

COPY build-appdir.sh AppRun /opt/
RUN chmod +x /opt/build-appdir.sh /opt/AppRun

WORKDIR /src
CMD ["/opt/build-appdir.sh"]
