# LegendaryOS

Atomowy system oparty na Fedorze (bootc). Obrazy budują workflowy w `.github/workflows/`:

| Workflow | Obraz | Zawartość |
|---|---|---|
| `build-desktop.yml` | `legendaryos-for-desktops:<galaz>` | KDE Plasma + **PxDE**, WezTerm + LegendaryOS Terminal, **LegendaryOS Files / Monitor / Editor / Installer / Media Writer / Builder**, `legendary`, **std-legendaryos** (Lua 5.5) |
| `build-server.yml` | `legendaryos-for-servers:latest` | bez GUI: std-legendaryos, `legendary`, LegendaryOS Builder, podman, cockpit. **Jeden obraz** — serwer nie ma gałęzi `classic`/`blue-environment` |
| `build-phone.yml` | `legendaryos-for-phones:<galaz>` (arm64) | Plasma Mobile + PxDE, std-legendaryos; opcjonalnie `system.img` + `vbmeta.img` (GSI) |

Obrazy lądują w `ghcr.io/<właściciel-repo>/…` (dla organizacji: `ghcr.io/legendaryos-linux-system/…`). Tagi desktopu: `classic`, `classic-YYYYMMDD`, `classic-<sha>`. Tagi serwera: `latest`, `YYYYMMDD`, `<sha>` (+ aliasy `classic` i `blue-environment` wskazujące na ten sam obraz, dla starszego Instalatora — `COMPAT_TAGS` w `build-server.yml`).

## Układ repo
```
Containerfile            bootc: for-desktops / for-servers (ARG EDITION, BRANCH, FEDORA_VERSION)
Containerfile.phone      rootfs arm64 dla telefonów (nie bootc)
config.yml               nazwa, wersja, wydanie i numeracja systemu + lista komponentów (wersje, ref, edycje) + toolchain
packages/                listy RPM (linia z "?" = opcjonalna)
scripts/                 skrypty budowy w Lua 5.5 + std-legendaryos: bootstrap Lua, toolchain H#, komponenty, pakiety, finalizacja
rootfs/                  pliki systemowe: usługi pierwszego startu i autologowania, konfiguracja bootc
installer/               anaconda.toml - konfiguracja instalatora Anaconda dla ISO (tworzenie użytkownika, język, strefa czasowa)
branding/applications/   wpisy menu (.desktop) aplikacji LegendaryOS - WYMAGANY katalog: Containerfile robi `COPY branding/`,
                         a build-component.lua instaluje <binarka>.desktop obok kazdej zbudowanej aplikacji
```

## Co jest w obrazie desktop
- **PxDE** instalowany przez własny skrypt PxDE (`install.sh`/`install.lua --system`); panel zamiast Dolphina i Konsole przypina LegendaryOS Files i Terminal.
- **Brak** Dolphina, Konsole, Kate i Plasma System Monitor (wykluczone w `config.yml` → `packages.exclude`).
- **Lua 5.5** (`/usr/bin/lua5.5`) + **std-legendaryos**: `/usr/share/lua/5.5/legendaryos`, rdzeń `/usr/lib/lua/5.5/legendaryos/core.so` → `require("legendaryos")`.
- Domyślne aplikacje (`/etc/xdg/mimeapps.list`): foldery → LegendaryOS Files, tekst → LegendaryOS Editor (gdy dany komponent się zbudował).
- `/usr/share/legendaryos/components.d/` – z jakiego commita zbudowano każdy komponent; `skipped-components` – co pominięto.

## Komponenty niegotowe
Komponent z pustym repozytorium (dziś: Files, Monitor, Editior) jest **pomijany z ostrzeżeniem**, a wpis w podsumowaniu joba to pokazuje. Gdy repozytorium ma kod, a budowa się wysypie – build się przerywa (ręcznie można to wyłączyć: `allow_component_failure`).
Nowy komponent = jeden wpis w `components:` w `config.yml` (H# `Bit.hk`, Cargo, Make albo `install.sh`).

## config.yml
Jedno źródło prawdy dla budowy (czytane przez `scripts/*.lua` przez `L.yaml`):

| Sekcja | Co deklaruje |
|---|---|
| `system` | `name`, `id`, `version`, `release` (nazwa wydania), `codename`, `numbering` (semver/calver), `version_format`, `fedora_base` |
| `editions` | per edycja: obraz, listy pakietów, usługi do włączenia, domyślny target, kontrole obrazu, konto startowe telefonu |
| `packages` | wykluczenia (zastępowane aplikacjami LegendaryOS), powłoka zastępcza telefonu, Copr WezTerma |
| `toolchain` | Lua (`tag`), std-legendaryos (`url`/`ref`), narzędzia H# (`version: latest` albo tag) |
| `components` | per narzędzie: `name`, `title`, `version`, `release`, `numbering`, `url`, `ref`, `binary`, `editions`, `branches`, `mode`, `handler`, `default_apps` |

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
- **Galąź `blue-environment` dla desktopu** nie ma jeszcze listy pakietów (`packages/desktop-blue-environment.txt`) – build kończy się czytelnym błędem. Domyślnie budowana jest tylko `classic`.
- **Telefon**: powstaje rootfs z Plasma Mobile (gdy jest w repo Fedory; inaczej Plasma Desktop). Warstwa startowa urządzenia (jądro, Halium/libhybris) nie jest częścią obrazu. Toolchain H# jest tylko x86_64, więc aplikacje H# (Files, Monitor) na arm64 są pomijane. Konto startowe `legendary` / `legendary` z wymuszoną zmianą hasła.
- Nazwy pakietów KDE dla Fedory 45 nie były sprawdzane na żywym repo; brakujące pakiety wymagane zatrzymają build z nazwą, a opcjonalne (`?`) są pomijane.
- `ID=fedora` w os-release (`system.id` w `config.yml`) **musi tak zostać**: bootc-image-builder składa nazwę dystrybucji z `ID`-`VERSION_ID`, a przy `ID=legendaryos` kończył się błędem `requested repository not found: for distribution "legendaryos-45"`. Tożsamość LegendaryOS niosą `NAME`, `PRETTY_NAME`, `VARIANT_ID` i `LEGENDARYOS_*`. `VERSION`/`VERSION_ID` w os-release zostają Fedory (bootc-image-builder dobiera po nich definicję dystrybucji); wersja LegendaryOS jest w `LEGENDARYOS_VERSION`, `LEGENDARYOS_RELEASE`, `LEGENDARYOS_CODENAME`.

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
