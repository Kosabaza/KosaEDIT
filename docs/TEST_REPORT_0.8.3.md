# KosaEdit 0.8.3 (16) — audio, długość ujęć i ikona / test report

14 października 2026. **758 kontroli programowych zaliczonych, 0 błędów w końcowych przebiegach.** Testy obejmują pełny Core i zmienione moduły. Trzy pominięte interakcje UI oraz walidacja plików ikony nie zwiększają sumy. [Podsumowanie JSON](qa/2026-10-14-v0.8.3/test-summary.json).

## Ciągłe reference audio

Poprzednia synchronizacja nadal korygowała AVPlayer.rate przy dryfcie, mimo usunięcia okresowych seeków. Nowy planner utrzymuje dokładne tempo operatora podczas ciągłego natywnego odtwarzania, także przy Follow LTC. Opóźnienie dekodera służy diagnostyce offsetu; sam dryft nie zmienia tempa. Wyrównanie początkowe, jawny seek/Resync, rzeczywiste skoki TC, zmiana kierunku, pauza i wyciszony fallback pozostają. Zegar realizacji i sterowanie mikserem nadal są niezależne od odtwarzacza.

Adapter zapamiętuje polecenie prędkości osobno dla każdego playera. Oczekiwanie na dane nie ponawia tego samego startu. K anuluje oczekujące wznowienie nawet w symulowanym stanie rate 0; L wysyła jeden nowy start. Wymiana playera i rzeczywista zmiana wyjścia resetują cache. Oba podglądy mają wyłączone natywne przyciski AVPlayerView, aby nie sterować reference audio poza timeline. Transport obsługują przyciski aplikacji i J/K/L. Konfiguracja itemu używa jednorazowo timeDomain zamiast spectral, zachowując miks wszystkich ścieżek. Zachowanie automatycznego oczekiwania pozostaje włączone. [Apple — algorytmy time-pitch](https://developer.apple.com/documentation/avfoundation/time-pitch-algorithm-settings), [Apple — automatyczne oczekiwanie](https://developer.apple.com/documentation/avfoundation/avplayer/automaticallywaitstominimizestalling).

Nowe testy integrują poprzednio wydaną prędkość dekodera zamiast narzucać pozycję z zegara przy każdej próbce. Dwa scenariusze po **180 symulowanych sekund**, z błędem zegara −250 PPM i jitterem o okresie **2 oraz 5 sekund**, dały każdy **0 seeków i 1 początkowy zapis rate**. Scenariusz **60 sekund** buforowania, także przy symulowanym rate 0, dał 0 seeków przed jawnym Resync i 1 zapis rate. Testy obejmują unmuted stan aplikacji, przy fizycznie inert odtwarzaczu; nie są odsłuchem.

Rzeczywisty FX6 został sprawdzony tylko do odczytu: po **30 sekund każdego z czterech kanałów**, po **1 440 000 próbek przy 48 kHz**, bez przerw w timestampach. Miks sprawdzono próbka po próbce wobec średniej czterech kanałów, bez różnic. To dekodowanie offline, nie pomiar post-processingu ani wyjścia SSL 2+. Rozmiar i mtime oryginału pozostały niezmienione. [Wyniki audio](qa/2026-10-14-v0.8.3/reference-audio-continuity-summary.json), [pakiety FX6](qa/2026-10-14-v0.8.3/fx6-packet-continuity-30s.json).

## Dokładna długość ujęcia

Pozorny limit 1853 wynikał z przycinania wpisanej liczby do końca utworu lub następnego bloku. Inspektor przechowuje teraz tekst lokalnie i zapisuje pełną liczbę po Enter albo opuszczeniu pola. Liczba jest wyświetlana bez grupowania: **1853**, nie **1.853**. Niekompletny wpis nie zmienia projektu; błędny separator zwraca czytelny komunikat.

Jawna długość zapisuje się dokładnie i może atomowo wydłużyć własny utwór. Kolejne utwory pozostają na miejscu; przy autoScene granicą jest początek następnego utworu, zawsze obowiązuje koniec doby TC. Kolizja wyjścia odrzuca operację bez cichego skrócenia i częściowych zmian. Zachowana jest kolejność istniejących ujęć Program/AUX, ich pozostałe pola, media i markery. Cofnięcie przywraca razem długość ujęcia i utworu. Modal Add/Edit obsługuje tę samą zasadę. Until next cut/Set duration to song end zachowują dotychczasowe granice; nearest-gap najpierw szuka w obecnym utworze. Przeciąganie krawędzi nadal korzysta z magnesu i ochrony przed kolizjami.

Sprawdzono **1853 → 10000 → 12000 klatek**, rzeczywistą edycję NSTextView, Enter i blur, błędne 1.853, nieaktualne ujęcie/projekt, zmianę zaznaczenia, ARM, konflikt, sąsiedni utwór i granice wszystkich formatów TC. J/K/L oraz cztery strzałki pozostają w edytowalnym polu bez seek/shuttle.

## Końcowe przebiegi

| Zestaw | Zaliczono | Dowód |
| --- | ---: | --- |
| Pełny Core, 34 suites | 275 | [Core](qa/2026-10-14-v0.8.3/core-final.log) |
| Stan aplikacji, transport, projekty i duration | 160 | [AppStore](qa/2026-10-14-v0.8.3/appstore-final.log) |
| Natywny interfejs i podglądy | 290 | [UI](qa/2026-10-14-v0.8.3/user-interface-final.log) |
| Dekodowanie i konfiguracja reference audio offline | 33 | [Audio](qa/2026-10-14-v0.8.3/reference-audio-continuity.log) |
| **Razem / total** | **758** | |

Testy synchronizatora są częścią Core; scenariusze ciągłości i osiem regresji długości są częścią AppStore. Nie liczymy ich ponownie. Baseline niezmienionych keyboard/Cue/Companion/hardware adapters opisuje [raport 0.8.2](TEST_REPORT_0.8.2.md). Logi initial i before są diagnostyką, nie końcowymi wynikami.

**SKIP:** w dwóch niewidocznych renderach SwiftUI nie udostępnia natywnego menu pola tytułu; filtrowanie pokrywają Core i natywne Cue z baseline. Opcjonalny checkbox automatycznej długości nie aktualizuje bindingu w takim oknie; model/store pozostają sprawdzone. Te trzy interakcje są poza liczbą 290. Harnessy używały adapterów inert, prywatnych preferencji i okien niepokazywanych na ekranie.

## Ikona i pakiet

Ikona wykorzystuje przesłany czerwony znak, zaakceptowany efekt 3D i wariant zmniejszenia 10% z ostatniej korekty. Built-in imagegen tworzy kompozycję; sips eksportuje rozdzielczości, a iconutil pakuje ICNS. Generatywne skalowanie jest przybliżone; rzeczywiste granice znaku są jawnie zapisane w QA. Sprawdzono przezroczyste narożniki, 10 wariantów 16–1024 px, CFBundleIconFile i zgodność ICNS z kopią w aplikacji. Oryginał jest zachowany. [Walidacja ikony](qa/2026-10-14-v0.8.3/icon-package.json), [prompt](../Assets/AppIcon/prompt.txt).

`build/KosaEdit.app`: **0.8.3 (16)**, arm64, minimum macOS 14.0. Release skompilowany bez ostrzeżeń w **51,44 s**; pakowanie wykorzystało gotowy build (**0,18 s**). Podpis ad hoc przeszedł deep/strict verification. SHA-256 binarki: `6644a9f99e8d4ee2d3b791e994fc3c34087f4afe55e025bfda1dd635fbf8305a`. Zweryfikowano **920 kluczy na język PL/EN**, zgodność JSON/strings/kopii w pakiecie, niezmieniony Companion 0.2.0 / API 0.5, narzędzia mediów i zamrożone źródła. [Manifest](qa/2026-10-14-v0.8.3/final-package.json), [podpis](qa/2026-10-14-v0.8.3/signature.log).

Cztery PDF-y: **84 strony** (manuale po 30, Companion po 12). Pełny render, kontaktówki i 16 szczegółowych kontroli stron: zero przekroczeń marginesów i usterek układu. Kopie w aplikacji zgadzają się z plikami wyjściowymi. [PDF QA](qa/2026-10-14-v0.8.3/pdf-review.md), [hashe](qa/2026-10-14-v0.8.3/pdf-final-files.json).

**Odsłuch na SSL 2+ i głośnikach MacBooka nie został wykonany.** Testy dowodzą usunięcia cyklicznych poleceń transportu i ciągłości zdekodowanych danych, nie gwarantują braku zacięć na fizycznym wyjściu. Live ATEM/LTC/capture również nie były uruchamiane.

## English

**758 software checks passed with no failures in final runs.** Complete Core and affected store, native UI and offline audio suites are counted once; three skipped UI interactions, icon-file checks and unchanged baselines are excluded.

Continuous native reference playback retains the operator's exact rate, including while following LTC. Decoder drift is diagnostic rather than a recurring pitch-rate adjustment. A separate command cache avoids restarting the same buffer request, handles K while waiting and resets on player/output changes. Both previews use application transport rather than independent AVPlayerView controls. Initial alignment, explicit Resync/seeks, genuine TC jumps, direction changes and muted unsupported-speed/reverse behavior remain. The show clock and switcher control remain independent.

Integrated decoder simulations with −250 PPM clock error and 2/5-second timestamp jitter each ran for 180 simulated seconds with zero seeks and one initial rate write. The 60-second waiting/recovery simulation also retained one rate request until explicit resync. Offline FX6 verification decoded 30 seconds per channel and compared 1,440,000 mixed samples with the average of all four channels, with zero timestamp gaps. These are simulation/reader checks, not audible SSL 2+ or MacBook playback tests.

The duration editor retains typed digits until Enter/blur, supports 1853 → 10000 → 12000 frames and atomically extends the owner song when permitted. Output collisions, autoScene's next-song boundary and TC midnight remain checked; no silent shortening or ripple of later songs occurs. Program/AUX order, media, markers, stale guards and armed edit locking are preserved. Native input retains J/K/L and arrows.

The **0.8.3 (16)** arm64 package targets macOS 14.0 and passed deep/strict ad-hoc signature verification. All 920 language keys, bundled PDFs, unchanged Companion/media tools and source hashes were verified. The supplied logo is now a 3D app icon with the requested 10% variant; generative sizing is approximate and measured bounds are recorded. All ten ICNS sizes and transparent corners were checked. All 84 PDF pages were rendered/reviewed, with 16 detail checks and zero layout defects. Physical audio and live hardware acceptance remain separate operator tests.
