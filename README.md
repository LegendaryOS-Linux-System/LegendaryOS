# LegendaryOS

Atomowy system oparty na Fedorze (bootc). Obrazy budują workflowy w `.github/workflows/`:

| Workflow | Obraz | Zawartość |
|---|---|---|
| `build-desktop.yml` | `legendaryos-for-desktops:<galaz>` | **3 gałęzie** (patrz niżej): `classic`, `blue`, `cosmic`. Wspólnie: LegendaryOS Files / Monitor / Editor / Installer / Media Writer / Builder, `legendary`, **std-legendaryos** (Lua 5.5), **motd** |
| `build-server.yml` | `legendaryos-for-servers:latest` | bez GUI: std-legendaryos, `legendary`, LegendaryOS Builder, motd, podman, cockpit. **Jeden obraz** — serwer nie ma gałęzi |
| `build-phone.yml` | `legendaryos-for-phones:<galaz>` (arm64) | **2 gałęzie**: `classic` (Plasma Mobile + PxDE) i `blue` (Blue Environment, interfejs dotykowy); opcjonalnie `system.img` + `vbmeta.img` (GSI) |
| `build-future.yml` | — | **for-future**: planowana, na razie placeholder (nic nie buduje) — patrz „Edycja For-future” |

## Edycja For-future (planowana)
`for-future` to zapowiedź nowej edycji. Jest zadeklarowana w `config.yml` (`status: planned`), ale **nie da się jej jeszcze zbudować** —
skrypty budowy i LegendaryOS-Builder kończą się czytelnym komunikatem. Zawartość i przeznaczenie nie są jeszcze ustalone.

Uruchomienie w przyszłości:
1. `config.yml`: usuń `status: planned`, dodaj `services` i ewentualnie `branches` (wtedy usuń `branchless`), dopisz `for-future` do `editions` komponentów.
2. `packages/future.txt`: uzupełnij listę pakietów.
3. `.github/workflows/build-future.yml`: zastąp placeholder prawdziwym workflow.
4. LegendaryOS-Builder: usuń `for-future` z `is_planned` w `src/images.h#`.

## Gałęzie (środowisko graficzne)

| gałąź | środowisko | menedzer logowania | desktop | telefon |
|---|---|---|---|---|
| `classic` | KDE Plasma + **PxDE**, WezTerm + LegendaryOS Terminal | SDDM | tak | tak |
| `blue` | **Blue Environment** (z HackerOS; Tauri + Svelte na labwc) | SDDM | tak (interfejs `default`) | tak (interfejs `phones`) |
| `cosmic` | **COSMIC** (System76, z repozytoriów Fedory) z własnymi `cosmic-files` / `cosmic-term` / `cosmic-edit` / `cosmic-store` | cosmic-greeter | tak | **nie** |

Dawna nazwa gałęzi `blue-environment` to dziś `blue` (tag `:blue`). Gałęzie i ich właściwości (menedzer logowania, sesja) opisuje sekcja `branches:` w `config.yml`,
a to, które edycje je mają — `editions.<edycja>.branches`. Różnice usług i kontroli obrazu między gałęziami to `editions.<edycja>.by_branch.<gałąź>`
(tabele się scalają, listy są podmieniane); `for-phones` z gałęzią `cosmic` kończy się czytelnym błędem.

Obrazy lądują w `ghcr.io/<właściciel-repo>/…` (dla organizacji: `ghcr.io/legendaryos-linux-system/…`). Tagi desktopu: `<galaz>`, `<galaz>-YYYYMMDD`, `<galaz>-<sha>` (np. `cosmic`, `cosmic-20261218`). Tagi serwera: `latest`, `YYYYMMDD`, `<sha>` (+ aliasy `classic`, `blue`, `cosmic` i dawny `blue-environment` wskazujące na ten sam obraz, dla starszego Instalatora — `COMPAT_TAGS` w `build-server.yml`).

## Układ repo
```
Containerfile            bootc: for-desktops / for-servers (ARG EDITION, BRANCH, FEDORA_VERSION)
Containerfile.phone      rootfs arm64 dla telefonów (nie bootc)
config.yml               nazwa, wersja, wydanie i numeracja systemu + lista komponentów (wersje, ref, edycje) + toolchain
packages/                listy RPM: common, desktop-{classic,blue,cosmic}, phone-{classic,blue}, server, future (placeholder) (linia z "?" = opcjonalna, "@grupa" = grupa dnf)
scripts/                 skrypty budowy w Lua 5.5 + std-legendaryos: bootstrap Lua, toolchain H#, zależności budowy, komponenty, pakiety, finalizacja
rootfs/                  pliki systemowe: usługi pierwszego startu i autologowania, konfiguracja bootc
installer/               anaconda.toml - konfiguracja instalatora Anaconda dla ISO (tworzenie użytkownika, język, strefa czasowa)
branding/applications/   wpisy menu (.desktop) aplikacji LegendaryOS - WYMAGANY katalog: Containerfile robi `COPY branding/`,
                         a build-component.lua instaluje <binarka>.desktop obok kazdej zbudowanej aplikacji
```

## Co jest w obrazie desktop
Opis dotyczy gałęzi `classic`; `blue` i `cosmic` — patrz „Gałęzie” wyżej oraz „Blue Environment” i „COSMIC” niżej.
- **PxDE** instalowany przez własny skrypt PxDE (`install.sh`/`install.lua --system`); panel zamiast Dolphina i Konsole przypina LegendaryOS Files i Terminal.
- **Brak** Dolphina, Konsole, Kate i Plasma System Monitor (wykluczone w `config.yml` → `packages.exclude`).
- **Lua 5.5** (`/usr/bin/lua5.5`) + **std-legendaryos**: `/usr/share/lua/5.5/legendaryos`, rdzeń `/usr/lib/lua/5.5/legendaryos/core.so` → `require("legendaryos")`.
- Domyślne aplikacje (`/etc/xdg/mimeapps.list`): foldery → LegendaryOS Files, tekst → LegendaryOS Editor (gdy dany komponent się zbudował).
- `/usr/share/legendaryos/components.d/` – z jakiego commita zbudowano każdy komponent; `skipped-components` – co pominięto.

## Blue Environment (gałąź `blue`)
Komponent `Blue-Environment` (`config.yml`, handler `blue`) klonuje `HackerOS-Linux-System/Blue-Environment` i buduje go `npm run build:tauri -- --no-bundle`
(desktop) albo `npm run build:tauri:phones -- --no-bundle` (telefon; wariant wybiera `ui:` komponentu). Do obrazu trafia `/usr/bin/blue-environment`,
sesja Wayland `/usr/share/wayland-sessions/blue-environment.desktop` (dla SDDM) i `/etc/xdg/Blue-Environment/config.hk` z kompozytorem **labwc**
(`compositor:` komponentu; dostępne też sway / wayfire). Narzędzia budowy (Node.js, WebKitGTK-devel…) instaluje `scripts/install-build-deps.lua` z pól
`build_deps` komponentu, tylko w etapie budowy tej gałęzi — nie trafiają do obrazu. Środowiska uruchomieniowe: `packages/desktop-blue.txt`, `packages/phone-blue.txt`.

## COSMIC (gałąź `cosmic`)
`packages/desktop-cosmic.txt`: grupa `@cosmic-desktop-environment` + jawnie rdzeń (`cosmic-session`, `cosmic-greeter`, `cosmic-comp`, `cosmic-term`, `cosmic-files`, `cosmic-settings`).
Menedzer logowania to `cosmic-greeter.service` zamiast SDDM; terminal to `cosmic-term` (WezTerm i LegendaryOS Terminal nie są tu instalowane — `install_wezterm: false`),
a domyślne aplikacje (foldery, tekst) zostają COSMIC-owe. PxDE, Plasma i SDDM nie wchodzą do obrazu. `finalize.lua` kontroluje obecność rdzenia COSMIC (`require_packages`).
Autologin z Anacondy (konto bez hasła) działa na razie tylko z SDDM (`classic`, `blue`); na `cosmic` jest pomijany, a logowanie obsługuje cosmic-greeter.

## motd
Komponent `motd` (`github.com/LegendaryOS-Linux-System/motd`, H#) instaluje `/usr/bin/motd`, wiadomości w 8 językach (`/usr/share/motd/messages`), `/etc/legendaryos/motd/motd.conf`
oraz hak logowania `/etc/profile.d/motd.sh` (i fish). Domyślną powłoką jest zsh, który nie zawsze czyta `profile.d`, więc `~/.zshrc` z `rootfs/common/etc/skel`
wywołuje `motd --login` **przed** instant promptem p10k (raz na powłokę; `motd disable` lub `~/.hushlogin` wyłącza). Konta ze starszym `~/.zshrc` działają dzięki
`/usr/libexec/legendaryos/motd` (cienki wrapper). Na arm64 (telefon) komponent jest pomijany — toolchain H# jest tylko x86_64. Zmiana języka: `motd set-lang pl`.

## Komponenty niegotowe
Komponent z pustym repozytorium (dziś: Files, Monitor, Editior) jest **pomijany z ostrzeżeniem**, a wpis w podsumowaniu joba to pokazuje. Gdy repozytorium ma kod, a budowa się wysypie – build się przerywa (ręcznie można to wyłączyć: `allow_component_failure`).
Nowy komponent = jeden wpis w `components:` w `config.yml` (H# `Bit.hk`, Cargo, Make albo `install.sh`).

## config.yml
Jedno źródło prawdy dla budowy (czytane przez `scripts/*.lua` przez `L.yaml`):

| Sekcja | Co deklaruje |
|---|---|
| `system` | `name`, `id`, `version`, `release` (nazwa wydania), `numbering` (semver/calver), `version_format`, `fedora_base` |
| `branches` | gałęzie: `title`, `display_manager`, `session` (nazwa sesji dla autologinu) |
| `editions` | per edycja: obraz, `branches`, listy pakietów, usługi do włączenia, domyślny target, kontrole obrazu (`require_commands`/`require_paths`/`require_packages`), konto startowe telefonu, `by_branch` (nadpisania per gałąź) |
| `packages` | wykluczenia (zastępowane aplikacjami LegendaryOS), powłoka zastępcza telefonu, Copr WezTerma |
| `toolchain` | Lua (`tag`), std-legendaryos (`url`/`ref`), narzędzia H# (`version: latest` albo tag) |
| `components` | per narzędzie: `name`, `title`, `version`, `release`, `numbering`, `url`, `ref`, `binary`, `editions`, `branches`, `mode`, `handler` (`auto`/`std`/`pxde`/`terminal`/`legendary`/`blue`/`motd`), `default_apps` (z opcjonalnym `branches`), `build_deps` |

Kopia pliku trafia do obrazu jako `/usr/share/legendaryos/config.yml`, a `components.d/<nazwa>` zapisuje wersję, wydanie i commit każdego komponentu.

## Skrypty (`scripts/`)
Wszystkie skrypty są w Lua 5.5 i używają **std-legendaryos** (`L.run`, `L.fs`, `L.yaml`, `L.http`…). Wyjątki, które nie mogą go używać z natury:
- `ensure-lua55.lua` — bootstrap (buduje Lua 5.5 i std-legendaryos), uruchamiany na systemowej Lua (`lua`, 5.4) — czysta Lua bez biblioteki;
- `make-vbmeta.lua` — używa tylko `string.pack`, więc działa też na `lua5.4` z apt na runnerze CI (std-legendaryos wykorzystuje, gdy jest dostępny).

## Pierwszy start
`LegendaryOS Installer` zapisuje `/var/lib/legendaryos/firstboot.lua`; usługa `legendaryos-firstboot.service` (`/usr/libexec/legendaryos/firstboot.lua`) ustawia hostname, locale, klawiaturę, strefę czasu, konto (z haszem hasła), sudo, SSH i autologin SDDM, po czym kasuje plik z haszem. Dane są walidowane, a plik wczytywany w pustym środowisku Lua.

## Instalator Anaconda (ISO)
Domyślnie `bootc-image-builder --type anaconda-iso` robi instalator **bezobsługowy**: instaluje na pierwszy dysk, o nic nie pyta
i nie tworzy konta (root zablokowany), więc po instalacji nie ma jak się zalogować. `installer/anaconda.toml` robi z niego instalator
**interaktywny**: własny kickstart bez partycjonowania i użytkownika (Anaconda pyta o dysk, język, klawiaturę, strefę, użytkownika
i hasło; `ostreecontainer` dopisuje sam bootc-image-builder) oraz moduły **Users**, **Localization** i **Timezone**.
Montują go jako `/config.toml` oba workflowy (`build_iso`) i LegendaryOS-Builder. Konto domyślne istnieje tylko w obrazie telefonu.

**Autologowanie:** Anaconda nie ma opcji „autologowanie”, ale ma „Wymagaj hasła do tego konta”. `legendaryos-autologin.service`
(`/usr/libexec/legendaryos/autologin.lua`, raz, przy pierwszym starcie) ustawia autologin SDDM dla zwykłego konta **bez hasła**
(puste pole hasła w `/etc/shadow`); konto z hasłem dostaje zwykły ekran logowania. Edycja serwerowa (bez SDDM) pomija ten krok.

## Konfiguracja repozytorium (GitHub)
- **Settings → Actions → Workflow permissions**: *Read and write*. Pierwsze wypchnięcie tworzy pakiet w ghcr jako prywatny – ustaw go na **public**, żeby Installer mógł go pobrać.
- Zmienne (opcjonalne): `LEGENDARYOS_REGISTRY` (inny rejestr, np. `ghcr.io/legendaryos`), `REGISTRY_USER` + sekret `LEGENDARYOS_TOKEN` (PAT używany do logowania do rejestru i wypychania obrazów; bez niego workflowy używają `GITHUB_TOKEN`), `PHONE_RUNNER`, `ZZC_URL` / `ZSI_URL` (kompilator Z# potrzebny do zbudowania `legendary`; bez nich `legendary` jest pomijany).
- Ręczne uruchomienie (*Run workflow*): wybór galęzi, wersji Fedory, `build_iso` (bootc-image-builder: ISO/qcow2/raw…), `build_gsi` (telefon).

## Znane ograniczenia
- **Nowa aplikacja z menu** = plik `branding/applications/<nazwa-binarki>.desktop` (nazwa jak pole `binary` w `config.yml`).
- **Gałęzie `blue` i `cosmic`** nie były jeszcze zbudowane na żywym runnerze: nazwy pakietów (WebKitGTK, COSMIC, labwc…) i sposób instalacji Blue Environment (`handlers.blue`) trzeba sprawdzić pierwszym buildem. Domyślnie budowana jest tylko `classic` (ręcznie: `blue`, `cosmic`, `all`).
- **Telefon**: gałąź `classic` to rootfs z Plasma Mobile (gdy jest w repo Fedory; inaczej Plasma Desktop), gałąź `blue` — Blue Environment w wariancie dotykowym (bez KDE). Warstwa startowa urządzenia (jądro, Halium/libhybris) nie jest częścią obrazu. Toolchain H# jest tylko x86_64, więc aplikacje H# (Files, Monitor) na arm64 są pomijane. Konto startowe `legendary` / `legendary` z wymuszoną zmianą hasła.
- Nazwy pakietów KDE dla Fedory 45 nie były sprawdzane na żywym repo; brakujące pakiety wymagane zatrzymają build z nazwą, a opcjonalne (`?`) są pomijane.
- `ID=fedora` w os-release (`system.id` w `config.yml`) **musi tak zostać**: bootc-image-builder składa nazwę dystrybucji z `ID`-`VERSION_ID`, a przy `ID=legendaryos` kończył się błędem `requested repository not found: for distribution "legendaryos-45"`. Tożsamość LegendaryOS niosą `NAME`, `PRETTY_NAME`, `VARIANT_ID` i `LEGENDARYOS_*`. `VERSION`/`VERSION_ID` w os-release zostają Fedory (bootc-image-builder dobiera po nich definicję dystrybucji); wersja LegendaryOS jest w `LEGENDARYOS_VERSION`, `LEGENDARYOS_RELEASE`; środowisko graficzne w `LEGENDARYOS_BRANCH` i `LEGENDARYOS_DESKTOP`. Nazwy kodowej (`codename`) system nie ma — pole usunięto z `config.yml`, `os-release` i `version_format`.

## Powłoka: zsh + Oh My Zsh (jak w HackerOS)

Domyślną powłoką wszystkich kont (nowe konta, root, konto startowe telefonu, konto z instalatora) jest **zsh**.
Konfiguracja jest identyczna jak w HackerOS: `~/.zshrc` i `~/.p10k.zsh` pochodzą z `rootfs/common/etc/skel/`,
a Oh My Zsh, motyw powerlevel10k oraz wtyczki `git`, `zsh-autosuggestions` i `zsh-syntax-highlighting` są klonowane
z GitHuba podczas budowy (`scripts/install-zsh.lua`) do `/etc/skel/.oh-my-zsh`.

`bash` nie jest powłoką użytkownika (brak `~/.bash*` i `bash-completion`), ale pakiet zostaje w systemie jako `/bin/sh` —
bez niego nie działają `rpm`, `dnf`, `systemd` ani `dracut`. Motyw p10k używa ikon Nerd Font (`POWERLEVEL9K_MODE=nerdfont-complete`),
więc terminal powinien mieć ustawioną czcionkę Nerd Font (np. MesloLGS NF).

## Narzędzia HackerOS (for-desktops i for-servers)

`/usr/share/HackerOS/hackeros-tools.squashfs` zawiera: `h#`/`hsharp` (z biblioteką `std`), `bit`, `hackerc`, `bytes`,
`hedit`, `ngt`, `hco`, `getit`. W `/usr/bin` są tylko wrappery; obraz montuje się sam przy pierwszym użyciu
(`run-hackeros-tools.automount`, odmontowanie po 10 min bezczynności). Bez systemd (kontener) wrapper rozpakowuje
obraz do `~/.cache/hackeros-tools`.

Wersje pochodzą z `packages/manifest.hk` w repozytorium HackerOS (`bytes`, `hco`: z plików projektów, gdy brak ich
w manifeście) i są pobierane w czasie budowy. Zainstalowane wersje: `cat /run/hackeros/tools/VERSIONS`.
Lista narzędzi: `config.yml` → `hackeros_tools`. Narzędzia są w edycjach `for-desktops` i `for-servers`; edycja `for-phones` nie ma
`/usr/share/HackerOS` (finalize.lua usuwa wspólne pliki).
