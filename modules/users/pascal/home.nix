{
  inputs,
  lib,
  ...
}:
{
  flake.homeModules.pascal =
    { pkgs, config, ... }:
    let
      # pkgsUnstable = import inputs.nixpkgs-unstable {
      #   system = pkgs.stdenv.hostPlatform.system;
      #   config = pkgs.config;
      # };
      isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
      isLinux = pkgs.stdenv.hostPlatform.isLinux;

      # Common dependencies for editors, such as language servers or formatters.
      editorDeps = pkgs.buildEnv {
        name = "editor-deps";
        paths = with pkgs; [
          # Languages
          go # required by the go vscode extension

          # Language Servers
          typescript-language-server
          vscode-langservers-extracted
          tailwindcss-language-server
          bash-language-server
          gopls
          golangci-lint-langserver
          nixd
          yaml-language-server
          ansible-language-server

          # Formatters / Linters
          biome
          prettier
          shfmt
          golangci-lint
          nixfmt
          yamlfmt
          yamllint
          ansible-lint
        ];
      };

      # Clears developer caches. Runs daily via launchd and on demand as `dev-cache-cleanup`.
      devCacheCleanup = pkgs.writeShellScriptBin "dev-cache-cleanup" ''
        set -u
        echo "== $(${pkgs.coreutils}/bin/date '+%F %T')"
        ${pkgs.coreutils}/bin/df -h /System/Volumes/Data | ${pkgs.coreutils}/bin/tail -1
        ${pkgs.go}/bin/go clean -cache || true
        ${pkgs.pnpm}/bin/pnpm store prune || true
        ${pkgs.nodejs}/bin/npm cache clean --force || true
        ${pkgs.coreutils}/bin/rm -rf "$HOME/Library/Caches/golangci-lint"
        # launchd jobs do not see the shell's Docker context, so point at OrbStack directly.
        export DOCKER_HOST="unix://$HOME/.orbstack/run/docker.sock"
        if ${pkgs.coreutils}/bin/timeout 20 ${pkgs.docker-client}/bin/docker info >/dev/null 2>&1; then
          ${pkgs.docker-client}/bin/docker builder prune -af | ${pkgs.coreutils}/bin/tail -1 || true
          # Keep recently built images; volumes are never touched, they may hold databases.
          ${pkgs.docker-client}/bin/docker image prune -af --filter "until=48h" | ${pkgs.coreutils}/bin/tail -1 || true
        else
          echo "Docker is not running, skipping"
        fi
        ${pkgs.coreutils}/bin/df -h /System/Volumes/Data | ${pkgs.coreutils}/bin/tail -1
      '';
    in
    {
      home.packages =
        let
          sharedPackages = with pkgs; [
            # Dev / Nix tools
            devenv
            nix-init
            nixd
            nixfmt

            # Kubernetes / Cloud / Containers
            cilium-cli
            clusterctl
            istioctl
            trivy
            dive
            hcloud
            kubelogin-oidc
            kubectl
            kubectl-cnpg
            kubectl-ktop
            kubectl-tree
            kubectx
            kubernetes-helm
            kubespy
            manifest-tool
            minio-client
            regclient

            # CLI utilities
            gh
            github-copilot-cli
            gitui
            glab
            glow
            jsonnet
            jsonnet-bundler
            jq
            yq
            pnpm
            nodejs
            just
            yazi
            herdr
          ];
          linuxPackages = lib.optionals isLinux (
            with pkgs;
            [
              nextcloud-client
            ]
          );
          darwinPackages = lib.optionals isDarwin (
            with pkgs;
            [
              # GUI apps
              slack

              # Maintenance
              devCacheCleanup
            ]
          );
          darwinArmPackages = lib.optionals (pkgs.stdenv.hostPlatform.system == "aarch64-darwin") (
            # with pkgs;
            [
            ]
          );
        in
        sharedPackages ++ linuxPackages ++ darwinPackages ++ darwinArmPackages;

      home.sessionPath = [
        # Ensure all editor tooling is in PATH, so that vscodium can access language servers and other tooling.
        "${editorDeps}/bin"
        "${config.home.homeDirectory}/.local/bin"
      ];

      home.sessionVariables = {
        EDITOR = "hx";
      };

      home.pointerCursor = lib.mkIf isLinux {
        enable = true;
        name = "Bibata-Modern-Classic";
        package = pkgs.bibata-cursors;
        size = 24;
        x11.enable = true;
      };

      home.shellAliases = {
        k = "kubectl";
      };

      home.shell.enableShellIntegration = true;

      # Hide last login message when opening a terminal
      home.file.".hushlogin".text = "";

      # https://wiki.archlinux.org/title/Steam#Faster_shader_pre-compilation
      home.file.".steam/steam/steam_dev.cfg" = lib.mkIf isLinux {
        text = ''
          unShaderBackgroundProcessingThreads 12
          @ShaderBackgroundProcessingThreads 12
        '';
      };

      # The state version is required and should stay at the version you
      # originally installed.
      home.stateVersion = "25.11";

      xdg.enable = true;
      xdg.configFile."herdr/config.toml".text = ''
        onboarding = false

        [theme]
        name = "catppuccin"

        auto_switch = true
        dark_name = "catppuccin"
        light_name = "catppuccin-latte"

        [terminal]
        new_cwd = "follow"

        [update]
        version_check = false
        manifest_check = false

        [keys]
        prefix = "ctrl+a"
        split_vertical = "prefix+|"
        split_horizontal = "prefix+minus"
        rename_tab = "prefix+,"

        [worktrees]
        directory = "~/.herdr/worktrees"

        [remote]
        manage_ssh_config = false

        [ui.toast]
        delivery = "terminal"
        delay_seconds = 1

        [advanced]
        scrollback_limit_bytes = 10000000
      '';

      accounts.email.accounts = {
        "pascal@sthamer.xyz" = {
          primary = true;
          address = "pascal@sthamer.xyz";
          realName = "Pascal Sthamer";
          userName = "pascal@sthamer.xyz";
          thunderbird = {
            enable = true;
            profiles = [ "pascal" ];
          };
          imap = {
            host = "mail.ips-hosting.com";
            port = 993;
            tls.enable = true;
          };
          smtp = {
            host = "mail.ips-hosting.com";
            port = 465;
            tls.enable = true;
          };
        };

        "sthamer.pascal@gmail.com" = {
          address = "sthamer.pascal@gmail.com";
          realName = "Pascal Sthamer";
          userName = "sthamer.pascal@gmail.com";
          thunderbird = {
            enable = true;
            profiles = [ "pascal" ];
          };
          flavor = "gmail.com";
        };

        "pascal.sthamer@ips-hosting.com" = {
          address = "pascal.sthamer@ips-hosting.com";
          realName = "Pascal Sthamer";
          userName = "pascal.sthamer@ips-hosting.com";
          thunderbird = {
            enable = true;
            profiles = [ "pascal" ];
          };
          imap = {
            host = "mail.ips-hosting.com";
            port = 993;
            tls.enable = true;
          };
          smtp = {
            host = "mail.ips-hosting.com";
            port = 465;
            tls.enable = true;
          };
        };

        "pascal.sthamer@einfach-gaming.de" = {
          address = "pascal.sthamer@einfach-gaming.de";
          realName = "Pascal Sthamer";
          userName = "pascal.sthamer@einfach-gaming.de";
          thunderbird = {
            enable = true;
            profiles = [ "pascal" ];
          };
          imap = {
            host = "mail.ips-hosting.com";
            port = 993;
            tls.enable = true;
          };
          smtp = {
            host = "mail.ips-hosting.com";
            port = 465;
            tls.enable = true;
          };
        };
      };

      accounts.calendar.accounts = {
        "pascal@sthamer.xyz" = {
          primary = true;
          remote = {
            type = "caldav";
            url = "https://mail.ips-hosting.com/dav/cal/pascal@sthamer.xyz";
            userName = "pascal@sthamer.xyz";
          };
          thunderbird = {
            enable = true;
            profiles = [ "pascal" ];
          };
        };
      };

      programs.aerospace = lib.mkIf isDarwin {
        enable = true;
        package = pkgs.aerospace;
        launchd.enable = false;
      };

      programs.alacritty = {
        enable = true;
        package = pkgs.alacritty;
        theme = "tokyo_night";
        settings = {
          window = {
            # Own translucency (niri blurs behind the terminal; the niri
            # window rule keeps the terminal surface itself fully opaque so
            # text stays sharp).
            opacity = 0.85;
            decorations = "Full";
            decorations_theme_variant = "None";
            padding = {
              x = 12;
              y = 12;
            };
          };
          font = {
            normal = {
              family = "JetBrainsMono Nerd Font Mono";
              style = "Regular";
            };
            bold = {
              family = "JetBrainsMono Nerd Font Mono";
              style = "Bold";
            };
            italic = {
              family = "JetBrainsMono Nerd Font Mono";
              style = "Italic";
            };
            bold_italic = {
              family = "JetBrainsMono Nerd Font Mono";
              style = "Bold Italic";
            };
            size = 18;
          };
          scrolling = {
            history = 10000;
            multiplier = 3;
          };
        };
      };

      programs.bat = {
        enable = true;
        package = pkgs.bat;
      };

      # element from nixpkgs is not built using element call feature flags.
      # We use the homebrew version instead for now on darwin
      programs.element-desktop = {
        enable = isLinux;
        package = pkgs.element-desktop;
      };

      programs.eza = {
        enable = true;
        package = pkgs.eza;
        colors = "auto";
        extraOptions = [
          "--smart-group"
          "--group-directories-first"
          "--icons=auto"
          "--git"
          "--git-repos-no-status"
        ];
      };

      programs.fd = {
        enable = true;
        package = pkgs.fd;
      };

      programs.chromium = {
        enable = isLinux;
        package = pkgs.chromium;
      };

      programs.firefox = {
        enable = isLinux;
        package = pkgs.firefox;
        configPath = "${config.xdg.configHome}/mozilla/firefox";
        languagePacks = [
          "de"
          "en-US"
        ];
        nativeMessagingHosts = [
          pkgs.kdePackages.plasma-browser-integration
        ];
        profiles = {
          "pascal" = {
            isDefault = true;
            extensions = {
              packages = with pkgs.nur.repos.rycee.firefox-addons; [
                onepassword-password-manager
                ublock-origin
                bypass-paywalls-clean
                auto-reject-cookies
                vue-js-devtools
                plasma-integration
              ];
            };
            # Tokyo Night Storm UI colors (no signed AMO theme exists; a
            # self-built theme XPI would be rejected by release Firefox).
            userChrome = ./firefox-tokyonight-user.css;
            bookmarks = {
              force = true;
              settings = [ ];
            };
            search = {
              force = true;
              default = "ddg";
            };
            settings = {
              "extensions.autoDisableScopes" = 0; # Automatically activate extensions.
              "sidebar.verticalTabs" = true;
              "intl.locale.requested" = "de,en-US";

              # Tokyo Night Storm userChrome (chrome/userChrome.css) and dark
              # content color scheme for websites.
              "toolkit.legacyUserProfileCustomizations.stylesheets" = true;
              "svg.context-properties.content.enabled" = true;
              "browser.theme.content-theme" = 0;
              "browser.theme.toolbar-theme" = 0;

              # AI
              "browser.ai.control.default" = "blocked";

              # Privacy / Telemetry
              "toolkit.telemetry.enabled" = false;
              "toolkit.telemetry.unified" = false;
              "toolkit.telemetry.archive.enabled" = false;
              "datareporting.healthreport.uploadEnabled" = false;
              "datareporting.policy.dataSubmissionEnabled" = false;
              "browser.ping-centre.telemetry" = false;
              "app.shield.optoutstudies.enabled" = false;
              "browser.newtabpage.activity-stream.feeds.telemetry" = false;
              "browser.newtabpage.activity-stream.telemetry" = false;
              "datareporting.healthreport.service.enabled" = false;
              "datareporting.sessions.current.clean" = true;
              "devtools.onboarding.telemetry.logged" = false;
              "toolkit.telemetry.bhrPing.enabled" = false;
              "toolkit.telemetry.firstShutdownPing.enabled" = false;
              "toolkit.telemetry.hybridContent.enabled" = false;
              "toolkit.telemetry.newProfilePing.enabled" = false;
              "toolkit.telemetry.prompted" = 2;
              "toolkit.telemetry.rejected" = true;
              "toolkit.telemetry.reportingpolicy.firstRun" = false;
              "toolkit.telemetry.server" = "";
              "toolkit.telemetry.shutdownPingSender.enabled" = false;
              "toolkit.telemetry.unifiedIsOptIn" = false;
              "toolkit.telemetry.updatePing.enabled" = false;

              # Pocket / Sponsored Content
              "extensions.pocket.enabled" = false;
              "browser.newtabpage.activity-stream.feeds.section.topstories" = false;
              "browser.newtabpage.activity-stream.showSponsored" = false;
              "browser.newtabpage.activity-stream.system.showSponsored" = false;

              # Tracking Protection
              "privacy.trackingprotection.enabled" = true;
              "privacy.trackingprotection.socialtracking.enabled" = true;
              "privacy.partition.network_state" = true;
              "privacy.partition.serviceWorkers" = true;

              # HTTPS / DNS
              "dom.security.https_only_mode" = true;

              # Disable Firefox DoH (use system resolver)
              "network.trr.mode" = 0;

              # Fingerprinting Resistance
              "privacy.resistFingerprinting" = true;

              # Referers
              "network.http.referer.XOriginPolicy" = 2;
              "network.http.referer.XOriginTrimmingPolicy" = 2;

              # Cookies
              "network.cookie.cookieBehavior" = 5;

              # Enable WebRTC support
              "media.peerconnection.enabled" = true;

              # Search Suggestions
              "browser.search.suggest.enabled" = false;
              "browser.urlbar.suggest.searches" = false;

              # UI annoyances
              "browser.startup.homepage" = "about:home";

              # Always restore the previous session without showing the
              # "restore session / new session" crash-recovery prompt.
              "browser.startup.page" = 3; # restore previous session on startup
              "browser.sessionstore.resume_from_crash" = false;

              "browser.aboutConfig.showWarning" = false;
              "browser.profiles.enabled" = false;
            };
          };
        };
      };

      programs.ghostty = {
        enable = isLinux;
        package = pkgs.ghostty;
        systemd.enable = isLinux;
        installBatSyntax = true;
        settings = {
          font-size = 18;
          font-family = "JetBrainsMono Nerd Font Mono";
          theme = "TokyoNight Night";
          # Own translucency; niri blurs behind the terminal.
          background-opacity = 0.85;
        };
      };

      programs.thunderbird = {
        enable = isLinux;
        package = pkgs.thunderbird;
        profiles = {
          pascal = {
            isDefault = true;
          };
        };
      };

      programs.fzf = {
        enable = true;
        package = pkgs.fzf;
      };

      programs.git = {
        enable = true;
        package = pkgs.git;
        settings = {
          user = {
            email = "pascal+github@sthamer.xyz";
            name = "Pascal Sthamer";
          };
          init.defaultBranch = "main";
          gpg.ssh = {
            program =
              if isDarwin then
                "/Applications/1Password.app/Contents/MacOS/op-ssh-sign"
              else
                "${lib.getExe' pkgs._1password-gui "op-ssh-sign"}";
          };
        };
        signing = {
          format = "ssh";
          key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPyuj6++UcmsipUhtY256OMnj7O+N+26/vA7D57VrnRl";
          signByDefault = false; # signing tags by default makes it harder to push lightweight tags
        };
        includes = [
          {
            path = "~/code/ips/.gitconfig";
            condition = "gitdir:~/code/ips/";
          }
          {
            path = "~/code/procyde/.gitconfig";
            condition = "gitdir:~/code/procyde/";
          }
          {
            path = "~/code/bwi/.gitconfig";
            condition = "gitdir:~/code/bwi/";
          }
        ];
      };

      # Writes the global go env file (`go env -w`), which also applies inside devenv shells.
      programs.go = {
        enable = true;
        package = null; # go itself comes from editorDeps and the devenv shells
        env = {
          # devenv sets GOPATH to .devenv/state/go, giving every project and worktree its own
          # module cache. Share a single cache instead; GOPATH/bin stays per project.
          GOMODCACHE = "${config.home.homeDirectory}/go/pkg/mod";
          # Keep module cache files writable so `rm -rf` on a project works.
          GOFLAGS = "-modcacherw";
        };
      };

      # Daily cleanup of developer caches that grow quickly with many parallel worktrees.
      # The Go build cache keys on the source path, so every worktree adds a full copy of its
      # packages; Go only trims entries unused for 5 days. Everything here is re-downloaded or
      # rebuilt on demand. Logs: ~/Library/Logs/dev-cache-cleanup.log
      launchd.agents.dev-cache-cleanup = lib.mkIf isDarwin {
        enable = true;
        config = {
          ProgramArguments = [
            "${devCacheCleanup}/bin/dev-cache-cleanup"
          ];
          # Every day at 12:00; launchd runs a missed run after the Mac wakes up.
          StartCalendarInterval = [
            {
              Hour = 12;
              Minute = 0;
            }
          ];
          ProcessType = "Background";
          LowPriorityIO = true;
          StandardOutPath = "${config.home.homeDirectory}/Library/Logs/dev-cache-cleanup.log";
          StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/dev-cache-cleanup.log";
        };
      };

      programs.helix = {
        enable = true;
        package = pkgs.helix;
        defaultEditor = true;
        ignores = [
          "!.gitignore"
        ];
        settings = {
          theme = "tokyonight_storm";
          editor.bufferline = "always";
        };
        languages = {
          javascript = {
            autoFormat = true;
            languageServers = [
              {
                name = "typescript-language-server";
                command = "${editorDeps}/bin/typescript-language-server";
                exceptFeatures = [ "format" ];
              }
              {
                name = "biome";
                command = "${editorDeps}/bin/biome";
              }
            ];
          };

          typescript = {
            autoFormat = true;
            languageServers = [
              {
                name = "typescript-language-server";
                command = "${editorDeps}/bin/typescript-language-server";
                exceptFeatures = [ "format" ];
              }
              {
                name = "biome";
                command = "${editorDeps}/bin/biome";
              }
            ];
          };

          html = {
            languageServers = [
              {
                name = "vscode-html-language-server";
                command = "${editorDeps}/bin/vscode-html-language-server";
              }
              {
                name = "tailwindcss-ls";
                command = "${editorDeps}/bin/tailwindcss-ls";
              }
            ];
          };

          css = {
            languageServers = [
              {
                name = "vscode-css-language-server";
                command = "${editorDeps}/bin/vscode-css-language-server";
              }
              {
                name = "tailwindcss-ls";
                command = "${editorDeps}/bin/tailwindcss-ls";
              }
            ];
          };

          json = {
            languageServers = [
              {
                name = "vscode-json-language-server";
                command = "${editorDeps}/bin/vscode-json-language-server";
                exceptFeatures = [ "format" ];
              }
              {
                name = "biome";
                command = "${editorDeps}/bin/biome";
              }
            ];
          };

          vue = {
            autoFormat = true;
            formatter = {
              command = "${editorDeps}/bin/prettier";
              args = [
                "--parser"
                "vue"
              ];
            };
            languageServers = [
              {
                name = "typescript-language-server";
                command = "${editorDeps}/bin/typescript-language-server";
              }
            ];
            plugins = [
              {
                name = "@vue/typescript-plugin";
                location = "${editorDeps}/lib/node_modules/@vue/typescript-plugin";
                languages = [ "vue" ];
              }
            ];
          };

          markdown = {
            autoFormat = true;
            formatter = {
              command = "${editorDeps}/bin/dprint";
              args = [
                "fmt"
                "--stdin"
                "md"
              ];
            };
          };

          go = {
            autoFormat = true;
            formatter = {
              command = "${editorDeps}/bin/goimports";
            };
            languageServers = [
              {
                name = "gopls";
                command = "${editorDeps}/bin/gopls";
              }
              {
                name = "golangci-lint-langserver";
                command = "${editorDeps}/bin/golangci-lint-langserver";
              }
            ];
          };

          bash = {
            languageServers = [
              {
                name = "bash-language-server";
                command = "${editorDeps}/bin/bash-language-server";
              }
            ];
            formatter = {
              command = "${editorDeps}/bin/shfmt";
            };
          };

          nix = {
            languageServers = [
              {
                name = "nixd";
                command = "${editorDeps}/bin/nixd";
              }
            ];
            formatter = {
              command = "${editorDeps}/bin/nixfmt";
            };
          };

          yaml = {
            languageServers = [
              {
                name = "yaml-language-server";
                command = "${editorDeps}/bin/yaml-language-server";
              }
              {
                name = "ansible-language-server";
                command = "${editorDeps}/bin/ansible-language-server";
              }
            ];
            formatter = {
              command = "${editorDeps}/bin/yamlfmt";
              args = [ "-" ];
            };
          };
        };
      };

      programs.k9s = {
        enable = true;
        package = pkgs.k9s;
      };

      programs.mcp = {
        enable = true;
        servers = { };
      };

      programs.opencode = {
        enable = true;
        enableMcpIntegration = true;
        # nixpkgs often has no prebuilt opencode for macOS, so Homebrew installs it there.
        package = if isDarwin then null else pkgs.opencode;
        settings = {
          # Add the procyde provider.
          providers = {
            procyde = {
              name = "Procyde Intelligent Assistant";
              "package" = "@opencode/ai/providers/openai-compatible";
              env = [
                "PIA_API_KEY"
              ];
              settings = {
                baseURL = "https://ai.procyde.online/v1";
              };
              models = {
                "PIA-1" = {
                  name = "PIA-1";
                };
              };
            };
          };

          # Use PIA-1 by default
          model = "procyde/PIA-1";

          # Do not allow to share conversations externally, as they may contain sensitive information
          share = "disabled";
        };

        # OpenCode 2 reads theme/keybinds from cli.json.
        cli = {
          theme = {
            name = "tokyonight-storm";
            mode = "dark";
          };
        }
        // lib.optionalAttrs isDarwin {
          diffs.wrap = "word";
          session = {
            sidebar = "auto";
            scrollbar = false;
            thinking = "show";
          };
          animations = true;
        };
      };

      # opencode recreates cli.json on its own, which would block the activation.
      xdg.configFile."opencode/cli.json".force = true;

      # Custom Tokyo Night Storm theme with a transparent background, so the
      # terminal's background-opacity and the compositor blur show through.
      xdg.configFile."opencode/themes/tokyonight-storm.json".source =
        ./opencode-tokyonight-storm.json;

      # TeamSpeak (Flatpak): Tokyo Night Storm style, recolored from the
      # installed DarkenTS theme (same layout, TN palette). Select it via
      # Extras → Options → Design → Style.
      #
      # The Flatpak sandbox has no /nix/store mount (its only file access is
      # persistent=.ts3client), so a home.file symlink would be dead inside
      # the app — deploy a real copy instead.
      home.activation.copyTs3TokyoNightStyle = config.lib.dag.entryAfter [ "linkGeneration" ] ''
        stylesDir="$HOME/.var/app/com.teamspeak.TeamSpeak3/.ts3client/styles"
        mkdir -p "$stylesDir"
        rm -f "$stylesDir/tokyonight_storm.qss"
        cp --dereference "${./ts3-tokyonight-storm.qss}" "$stylesDir/tokyonight_storm.qss"
      '';

      programs.ssh = {
        enable = true;
        enableDefaultConfig = false;
        settings =
          let
            opagent =
              if isDarwin then
                "\"${config.home.homeDirectory}/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock\""
              else
                "${config.home.homeDirectory}/.1password/agent.sock";
          in
          {
            "*" = {
              ForwardAgent = false;
              AddKeysToAgent = "no";
              Compression = false;
              ServerAliveInterval = 15;
              ServerAliveCountMax = 4;
              HashKnownHosts = false;
              UserKnownHostsFile = "~/.ssh/known_hosts";
              ControlMaster = "no";
              ControlPersist = "no";
              IdentityAgent = opagent;
            };
            "*.ips-hosting.com" = {
              User = "ips-hosting";
            };
            "pandora" = {
              User = "root";
              Hostname = "85.10.204.26";
            };
            "z-dev" = {
              User = "ubuntu";
              Hostname = "168.119.75.106";
              Port = 2221;
              LocalForward = [
                {
                  bind.port = 30080;
                  host.address = "localhost";
                  host.port = 30080;
                }
                {
                  bind.port = 32080;
                  host.address = "localhost";
                  host.port = 32080;
                }
                {
                  bind.port = 32443;
                  host.address = "localhost";
                  host.port = 32443;
                }
                {
                  bind.port = 4711;
                  host.address = "localhost";
                  host.port = 4711;
                }
              ];
            };
          };
      };

      programs.starship = {
        enable = true;
        package = pkgs.starship;
        presets = [
          "nerd-font-symbols"
        ];
        settings = {
          kubernetes = {
            disabled = true;
          };
        };
      };

      programs.tmux = {
        enable = true;
        package = pkgs.tmux;
        clock24 = true;
        escapeTime = 0;
        focusEvents = true;
        historyLimit = 25000;
        aggressiveResize = true;
        baseIndex = 1;
        shortcut = "a";
        keyMode = "vi";
        mouse = true;
        newSession = false;
        secureSocket = true;
        terminal = "screen-256color";
        plugins = [
          pkgs.tmuxPlugins.resurrect
        ];
        sensibleOnTop = true;
        extraConfig = ''
          # Increase tmux messages display duration from 750ms to 4s
          set -g display-time 4000

          # Refresh 'status-left' and 'status-right' more often, from every 15s to 2s
          set -g status-interval 2

          # Emacs key bindings in tmux command prompt (prefix + :) are better than
          # vi keys, even for vim users
          set -g status-keys emacs

          # Easier and faster switching between next/prev window
          bind C-p previous-window
          bind C-n next-window

          # Better pane splitting (and keep current path)
          bind | split-window -h -c "#{pane_current_path}"
          bind - split-window -v -c "#{pane_current_path}"
          bind c new-window -c "#{pane_current_path}"

          # Vim-style pane navigation
          bind h select-pane -L
          bind j select-pane -D
          bind k select-pane -U
          bind l select-pane -R

          # Vim-style pane resizing
          bind -r H resize-pane -L 5
          bind -r J resize-pane -D 5
          bind -r K resize-pane -U 5
          bind -r L resize-pane -R 5

          # Bind config using r
          bind r source-file ~/.config/tmux/tmux.conf \; display "Config reloaded!"
        '';
      };

      programs.vscodium = {
        enable = true;
        package = pkgs.vscodium;
        mutableExtensionsDir = true; # There are extensions like antfu.iconify that are not available via nix
        profiles.default = {
          enableUpdateCheck = false;
          extensions = [
            pkgs.vscode-extensions.redhat.vscode-yaml
            pkgs.vscode-extensions.esbenp.prettier-vscode
            pkgs.vscode-extensions.ms-python.python
            pkgs.vscode-extensions.redhat.ansible
            pkgs.vscode-extensions.vue.volar
            pkgs.vscode-extensions.golang.go
            pkgs.vscode-extensions.prisma.prisma
            pkgs.vscode-extensions.hashicorp.hcl
            pkgs.vscode-extensions.biomejs.biome
            pkgs.vscode-extensions.mikestead.dotenv
            pkgs.vscode-extensions.github.github-vscode-theme
            pkgs.vscode-extensions.github.vscode-github-actions
            pkgs.vscode-extensions.jnoortheen.nix-ide
            pkgs.vscode-extensions.ms-python.python
            pkgs.vscode-extensions.ms-python.vscode-python-envs
            pkgs.vscode-extensions.bradlc.vscode-tailwindcss
            pkgs.vscode-extensions.oxc.oxc-vscode
            pkgs.vscode-extensions.enkia.tokyo-night
          ];
          userSettings = {
            "[ansible]" = {
              "editor.defaultFormatter" = "redhat.vscode-yaml";
            };
            "[yaml]" = {
              "editor.defaultFormatter" = "redhat.vscode-yaml";
            };
            "[jsonc]" = {
              "editor.defaultFormatter" = "vscode.json-language-features";
            };
            "[json]" = {
              "editor.defaultFormatter" = "esbenp.prettier-vscode";
            };
            "[helm]" = {
              "editor.formatOnSave" = false;
            };

            # Ansible / Redhat
            "redhat.telemetry.enabled" = false;
            "ansible.lightspeed.enabled" = false;

            # Nix integration
            "nix.enableLanguageServer" = true;
            "nix.serverPath" = "nixd";
            "nix.formatterPath" = "nixfmt";
            "nix.serverSettings" = {
              "nixd" = {
                "formatting" = {
                  "command" = [ "nixfmt" ];
                };
              };
            };

            # Appearance (Tokyo Night across editors, terminals and shell)
            "window.autoDetectColorScheme" = true;
            "workbench.colorTheme" = "Tokyo Night";
            "workbench.preferredLightColorTheme" = "Tokyo Night Light";
            "workbench.preferredDarkColorTheme" = "Tokyo Night";
            "workbench.iconTheme" = "material-icon-theme";
            "workbench.sideBar.location" = "right";
            "editor.fontFamily" = "JetbrainsMono Nerd Font";
            "editor.fontSize" = 13;
            "editor.minimap.enabled" = false;

            # Miscellaneous
            "editor.formatOnSave" = true;
            "files.autoSave" = "afterDelay";
            "json.schemaDownload.trustedDomains" = {
              "https://schemastore.azurewebsites.net/" = true;
              "https://raw.githubusercontent.com/microsoft/vscode/" = true;
              "https://raw.githubusercontent.com/devcontainers/spec/" = true;
              "https://www.schemastore.org/" = true;
              "https://json.schemastore.org/" = true;
              "https://json-schema.org/" = true;
              "https://developer.microsoft.com/json-schemas/" = true;
              "https://biomejs.dev" = true;
            };
          };
        };
      };

      programs.zsh.enable = true;
      programs.zsh.dotDir = "${config.xdg.configHome}/zsh";
      # OrbStack adds this line to .zprofile itself, but the file is managed here.
      programs.zsh.profileExtra = lib.mkIf isDarwin ''
        source ~/.orbstack/shell/init.zsh 2>/dev/null || :
      '';
    };
}
