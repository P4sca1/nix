# Claude Desktop, repackaged from Anthropic's official apt repository.
# Version and hash live in ./source.json, written by ./update.sh.
#
# Packaging based on github:tomsch/claude-desktop-nix (MIT).
{
  lib,
  stdenvNoCC,
  fetchurl,
  dpkg,
  makeWrapper,
  autoPatchelfHook,
  wrapGAppsHook3,
  alsa-lib,
  at-spi2-atk,
  at-spi2-core,
  atk,
  cairo,
  cups,
  dbus,
  expat,
  gdk-pixbuf,
  glib,
  gtk3,
  libdrm,
  libGL,
  libxkbcommon,
  mesa,
  nspr,
  nss,
  pango,
  pipewire,
  libx11,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxrandr,
  libxcb,
  libxshmfence,
  systemdLibs,
  libseccomp,
  libcap_ng,
  libnotify,
  libsecret,
}:

let
  source = lib.importJSON ./source.json;
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "claude-desktop";
  inherit (source) version;

  src = fetchurl {
    url = "https://downloads.claude.ai/claude-desktop/apt/stable/pool/main/c/claude-desktop/claude-desktop_${finalAttrs.version}_amd64.deb";
    inherit (source) hash;
  };

  nativeBuildInputs = [
    dpkg
    makeWrapper
    autoPatchelfHook
    wrapGAppsHook3
  ];

  buildInputs = [
    alsa-lib
    at-spi2-atk
    at-spi2-core
    atk
    cairo
    cups
    dbus
    expat
    gdk-pixbuf
    glib
    gtk3
    libdrm
    libGL
    libxkbcommon
    mesa
    nspr
    nss
    pango
    pipewire # libpipewire-0.3.so.0 for claude-native-binding.node
    libx11
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxrandr
    libxcb
    libxshmfence
    libseccomp
    libcap_ng
    systemdLibs # libudev.so.1
  ];

  # Electron dlopen()s many of its libraries (libGL, libsecret, libnotify,
  # ...), so they must be findable at runtime, not just at link time. Put them
  # on the RUNPATH of Claude's own binaries rather than in LD_LIBRARY_PATH:
  # the environment variable is inherited by every child process and breaks
  # them. With it, "open in default browser" started Firefox with Claude's
  # older NSS ahead of its own; Firefox died with "Couldn't load XPCOM" while
  # xdg-open still reported success.
  appendRunpaths = lib.makeLibraryPath (
    finalAttrs.buildInputs
    ++ [
      libnotify
      libsecret
    ]
  );

  dontConfigure = true;
  dontBuild = true;
  # Wrapped once in postFixup, together with our own flags.
  dontWrapGApps = true;

  unpackPhase = ''
    runHook preUnpack
    # Plain `dpkg-deb -x` fails in the Nix build sandbox: it tries to restore
    # the setuid bit on usr/lib/claude-desktop/chrome-sandbox, which the
    # sandbox refuses. Extract through tar so the permissions can be dropped.
    dpkg-deb --fsys-tarfile $src | tar --no-same-permissions --no-same-owner -x
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib $out/share
    cp -r usr/lib/claude-desktop $out/lib/claude-desktop
    cp -r usr/share/icons usr/share/applications usr/share/pixmaps $out/share/

    # Main entry plus the NewChat/NewCode actions.
    substituteInPlace $out/share/applications/com.anthropic.Claude.desktop \
      --replace-fail "Exec=claude-desktop" "Exec=$out/bin/claude-desktop"

    runHook postInstall
  '';

  postFixup = ''
    # --no-sandbox: Chromium's SUID sandbox cannot work from the Nix store.
    #
    # --password-store: Electron only picks the libsecret backend for desktops
    # it knows (GNOME, KDE, ...). Elsewhere (e.g. niri) it falls back to
    # "basic_text", which Claude treats as "safeStorage not available" and
    # keeps the login token in memory only -> re-login after every reboot.
    makeWrapper $out/lib/claude-desktop/claude-desktop $out/bin/claude-desktop \
      "''${gappsWrapperArgs[@]}" \
      --add-flags "--no-sandbox" \
      --add-flags "--enable-features=UseOzonePlatform,WaylandWindowDecorations" \
      --add-flags "--ozone-platform=wayland" \
      --add-flags "--enable-wayland-ime" \
      --add-flags "--wayland-text-input-version=3" \
      --add-flags "--password-store=gnome-libsecret"

    if grep -aq LD_LIBRARY_PATH $out/bin/claude-desktop; then
      echo "claude-desktop wrapper must not export LD_LIBRARY_PATH" >&2
      exit 1
    fi
  '';

  meta = {
    description = "Claude Desktop app (official Linux build)";
    homepage = "https://claude.com/download";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
    mainProgram = "claude-desktop";
  };
})
