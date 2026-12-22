# KosaEdit 0.8.1 (14) — zoom, długie ujęcia i ciągłość odsłuchu / test report

14 października 2026. **887 kontroli programowych zaliczonych, 0 błędów w końcowych przebiegach.** Sprawdzono pełny Core oraz zmienione moduły aplikacji. To kontrole modeli, harnessów i natywnych niewidocznych okien; nie oznaczają pełnych realizacji na sprzęcie. Jedno opcjonalne kliknięcie checkboxa jest pominięte i nie zwiększa sumy. Wyniki: [test-summary.json](qa/2026-10-14-v0.8.1/test-summary.json).

## Zakres zmian i weryfikacji

- **Zoom i cały timeline:** + lub = przybliża, - oddala aktywny Camera lanes/Edit track. Fit obejmuje Selected song lub Whole setlist, również wielodniową setlistę w wąskim panelu. Testy sprawdzają logarytmiczny suwak, rzeczywisty czas DF/NDF, zapis małego zoomu, klawiaturę numeryczną i polską oraz ARM/LTC/REC bez zmiany transportu. Natywny host zachowuje punkt odniesienia przy zoomie, uwzględnia rzeczywistą szerokość clip view i odrzuca nieaktualny callback resize.
- **Przegląd małej skali:** Canvas przedstawia zagregowane kolory, luki i osobne zaznaczenie/aktywność. Trafienie wybiera rzeczywiste ujęcie na właściwej trasie, zamiast reprezentanta koloru; wybór zachowuje zegar. Dwuklik otwiera edytor albo dodawanie. Markery są cienkimi liniami z dostępem do najbliższego rzeczywistego markera. Testy sprawdzają także gęstą setlistę i wąskie okno. Do przeciągania krawędzi należy przybliżyć widok.
- **Długie ujęcia:** New shot duration akceptuje do 86400 sekund (24 h) i zapisuje to ustawienie. Edytor pokazuje klatki oraz sekundy i ma Set duration to song end. Testy obejmują długie długości, nieprawidłowe preferencje, zmianę zakresu bez wpływu na AUX oraz granice utworu i doby TC. Quick add ogranicza domyślny blok do końca doby; kolizje pozostają sprawdzane.
- **Dźwięk referencyjny:** usunięto automatyczny hard seek powtarzany co dwie sekundy przy dryfcie ciągłego native playback. Korekta rate jest filtrowana i zmieniana rzadziej. Ready observer przygotowuje ścieżki raz na item; testy zachowują ostatni scrub przed gotowością i odrzucają stare ready/completion. Buforowanie wznawia z bieżącym żądanym tempem. Reference offset i jawny Resync reference wyrównują wyłącznie podgląd, zachowując timeline, ARM i mikser. Pauza, jawny seek, skoki TC oraz wyciszony fallback nadal działają.

## Końcowe wyniki

| Zestaw / suite | Zaliczone / passed | Log |
|---|---:|---|
| Swift Testing — 33 suites | 260 | [Core](qa/2026-10-14-v0.8.1/core-final.log) |
| AppStore | 143 | [AppStore](qa/2026-10-14-v0.8.1/appstore-final.log) |
| Native timeline | 54 | [Host](qa/2026-10-14-v0.8.1/timeline-host-final.log) |
| Timeline keyboard | 144 | [Klawiatura](qa/2026-10-14-v0.8.1/timeline-zoom-keyboard.log) |
| User interface / overview | 218 | [UI](qa/2026-10-14-v0.8.1/timeline-overview-ui.log) |
| Project configuration | 29 | [DTO](qa/2026-10-14-v0.8.1/project-configuration-final.log) |
| Reference audio wraz z FX6 | 29 | [Audio / FX6](qa/2026-10-14-v0.8.1/reference-audio-final.log) |
| Enumeracja wyjść audio | 10 | [Wyjścia audio](qa/2026-10-14-v0.8.1/audio-output-final.log) |
| **Razem / total** | **887** | |

Zestawy zoomu, overview i synchronizatora są już częścią 260 testów Core; ich osobne logi nie zwiększają sumy. Fixture Reference audio jest liczone raz, razem z odczytem prawdziwego FX6. Moduł Companion 0.2.0 jest niezmieniony: [baseline 0.8.0](qa/2026-10-14-v0.8.0/test-summary.json) potwierdza 65 kontroli API, 24 modułu i 1 packaged IPC. Nie powtarzano ich i nie dodawano do 887. Weryfikacja paczki potwierdza identyczny hash modułu.

Produkcyjny kod obsługi podglądu sprawdzono z testowym dekoderem: **180 sekund symulowanego ciągłego odtwarzania dało 0 seeków i 2 zapisy rate**; **60 sekund buforowania/wznawiania również dało 0 seeków i 2 zapisy rate**. Liczby są zapisane w logu AppStore i JSON podsumowania; te kontrole są już w jego 143 wynikach. Nie wykonywano odsłuchu na fizycznym wyjściu. Rzeczywisty FX6 został odczytany i zdekodowany przez trzy sekundy dla każdego z czterech kanałów, bez zmiany pliku; nie jest to konwersja całego materiału.

**SKIP UI:** opcjonalne natywne kliknięcie checkboxa automatycznej długości nie aktualizuje bindingu w niewidocznym oknie SwiftUI. Draft/model/AppStore są sprawdzone. Gesty overview testowano przez ten sam handler używany w produkcji, a nie przez fizyczne kliknięcie okna. SKIP nie zwiększa 218 wyników UI ani sumy 887.

## Pakiet i PDF

`build/KosaEdit.app`: **0.8.1 (14)**, Apple Silicon arm64, minimum macOS 14.0. [Kompilacja release](qa/2026-10-14-v0.8.1/release-compile.log) przeszła w 53,05 s bez ostrzeżeń; [pakowanie](qa/2026-10-14-v0.8.1/release-build.log) użyło gotowego builda z kontrolnym przebiegiem 0,16 s. Podpis ad hoc przeszedł deep/strict verification. SHA-256 binarki: `1d7cfba73c2cca65c00deecd3c9173e50ed5c375d750e48cf9db607118c7e277`.

Zweryfikowano **878 kluczy PL/EN**, zgodność JSON i Localizable.strings, dołączone PDF-y, moduł Companion 0.2.0 / API 0.5 / Feedback 1 oraz arm64 FFmpeg/ffprobe z metadanymi redystrybucji. [final-package.json](qa/2026-10-14-v0.8.1/final-package.json), [signature.log](qa/2026-10-14-v0.8.1/signature.log).

Manuale PL/EN mają po 29 stron, instrukcje Companion po 12: **82 strony PDF**. Wszystkie wyrenderowano i przejrzano na kontaktówkach, 16 stron dodatkowo w pełnym rozmiarze. Zero przekroczeń granic tekstu i znalezionych usterek układu. Po ostatniej korekcie 80 renderów pozostało identycznych; obie strony zoomu przejrzano ponownie. [PDF QA](qa/2026-10-14-v0.8.1/pdf-qa-summary.json), [sumy plików](qa/2026-10-14-v0.8.1/pdf-final-files.json), [opis przeglądu](qa/2026-10-14-v0.8.1/pdf-review.md).

Fizyczny odsłuch, ATEM, generator LTC, capture i produkcyjny Companion/StreamDeck wymagają osobnej próby operatora. Testy używały adapterów inert, prywatnych preferencji i niewidocznych okien. Manual opisuje sprawdzenie odsłuchu 1x, buffering/offset oraz jawny Resync na właściwym materiale i wyjściu.

## English

**887 software checks passed with no failures in the final runs.** The table covers the complete Core suite and affected application harnesses. One optional native-checkbox interaction is skipped and excluded. Zoom/overview/audio-synchronizer subsets are already included in Core; the reference-audio fixture is counted once. Unchanged Companion 0.2.0 retains the verified 0.8.0 baseline, whose API/module/packaged-IPC checks are excluded from this version's total.

Focused +/=/- controls zoom without changing transport, including while armed, following LTC or recording switches. Fit handles the selected song or entire setlist, including several days in a narrow panel. Overview uses bounded Canvas drawing while selecting actual shots and markers. Zoom in before dragging subpixel shots. Defaults support shots up to 24 h; song/day bounds, collision checks, persistence and the song-end duration button are covered.

Continuous native reference playback no longer seeks periodically because of drift. Filtered, less frequent rate correction, one-time ready/track preparation and stale callback rejection preserve continuity. Buffer recovery retains its requested rate; explicit Resync aligns reference media alone. In production media hooks with an injected decoder, **180 simulated seconds of playback and 60 simulated seconds of buffering/recovery each produced zero seeks and two rate writes**. These checks are included in AppStore; physical audio listening was not performed. The FX6 fixture verifies read-only decoding of three seconds per channel, not conversion of the entire file.

The automatic-duration checkbox interaction is skipped in the unordered SwiftUI window, without adding a pass. Draft/model/store coverage remains. Overview gestures use the actual production handler; physical window clicking was not tested.

The **0.8.1 (14)** arm64 package targets macOS 14.0 and passed deep/strict ad-hoc signature verification. Release compilation took 53.05 s with no warnings; packaging reused it with a 0.16 s cached check. Both languages have **878 matching keys**, and bundled PDFs, Companion 0.2.0 and media tools were verified. All **82 PDF pages** were rendered/reviewed, including 16 full-page detail checks, with zero layout defects. Physical audio, live ATEM/LTC/capture and production Companion/StreamDeck acceptance remain separate operator checks.
