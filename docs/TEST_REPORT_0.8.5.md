# KosaEdit 0.8.5 (18) - audyt modułów i pełna obsługa myszy

14 października 2026 / 14 October 2026

## Wynik

**2390 kontroli programowych zaliczonych, 0 błędów w końcowych przebiegach.** Liczba obejmuje testy Core i niezależne asercje pozostałych zestawów. Trzy opcjonalne pominięcia normalnego UI, powtórzenia diagnostyczne, benchmarki, cztery ręczne gesty CUA i kontrole pakietu/PDF-ów są poza sumą. Nowe testy będą uruchamiane także przez `Scripts/test.sh`.

| Zestaw | Zaliczono | Końcowy dowód w qa/2026-10-14-v0.8.5 |
| --- | ---: | --- |
| Core, 34 suites | 276 | [Core](qa/2026-10-14-v0.8.5/core-final.log) |
| Stan aplikacji, projekty, zapis i inspekcja | 165 | [AppStore](qa/2026-10-14-v0.8.5/appstore-final.log) |
| Pełny normalny interfejs | 328 | [UI](qa/2026-10-14-v0.8.5/user-interface-final.log) |
| Pełne okno, kolejka myszy i gęsty timeline | 210 | [Mouse routing](qa/2026-10-14-v0.8.5/timeline-mouse-routing-final.log) |
| Indeksy, render i plan gestów | 65 | [Render cache](qa/2026-10-14-v0.8.5/timeline-render-cache-final.log) |
| Natywny host timeline | 54 | [Host](qa/2026-10-14-v0.8.5/timeline-host-final.log) |
| Klawiatura timeline | 144 | [Klawiatura](qa/2026-10-14-v0.8.5/timeline-keyboard-final.log) |
| Host paneli, okna, układy i pasywne obserwatory | 325 | [Workspace host](qa/2026-10-14-v0.8.5/workspace-host-audit.log) |
| Conductor, LTC/holdover/transport/wyjścia | 92 | [Conductor](qa/2026-10-14-v0.8.5/conductor-audit-final.log) |
| Model odtwarzania i interpolacja | 19 | [Playback](qa/2026-10-14-v0.8.5/playback-audit.log) |
| Capture preview, syntetyczne próbki | 9 | [Preview](qa/2026-10-14-v0.8.5/capture-preview-audit.log) |
| Zapis MOV, syntetyczny obraz i dźwięk | 7 | [Capture recording](qa/2026-10-14-v0.8.5/capture-recording-audit.log) |
| Model workspace, import/eksport/układy | 114 | [Workspace](qa/2026-10-14-v0.8.5/workspace-audit.log) |
| Dziewięć paneli przy różnych szerokościach | 145 | [Panel layout](qa/2026-10-14-v0.8.5/panel-layout-audit.log) |
| Widoki Director/Operator, PL/EN | 82 | [Monitor layout](qa/2026-10-14-v0.8.5/monitor-layout-audit.log) |
| Szybka edycja nazw kamer | 13 | [Source editor](qa/2026-10-14-v0.8.5/source-name-editor-audit.log) |
| Strona operatora w WebKit, PL/EN | 30 | [WebKit](qa/2026-10-14-v0.8.5/operator-view-audit-final.log) |
| Wyjścia audio, enumeracja bez strumienia | 10 | [Audio devices](qa/2026-10-14-v0.8.5/audio-output-devices-audit.log) |
| Panel alternatywnej kamery i okno właściciela | 31 | [Camera choice](qa/2026-10-14-v0.8.5/camera-choice-audit-final.log) |
| Nazwy ujęć w Cue, menu i ręczny edytor | 33 | [Cue title](qa/2026-10-14-v0.8.5/shot-title-cue-audit.log) |
| Waveform | 15 | [Waveform](qa/2026-10-14-v0.8.5/waveform-final.log) |
| Enkoder stanu sieciowego | 12 | [Encoder](qa/2026-10-14-v0.8.5/remote-encoder-audit.log) |
| Inspekcja mediów | 11 | [Media](qa/2026-10-14-v0.8.5/media-audit.log) |
| Konfiguracja projektu | 29 | [Configuration](qa/2026-10-14-v0.8.5/project-configuration-audit.log) |
| Zaufane narzędzia mediów | 14 | [Media tools](qa/2026-10-14-v0.8.5/trusted-media-tools-audit.log) |
| Audio referencyjne offline | 33 | [Audio](qa/2026-10-14-v0.8.5/reference-audio-audit.log) |
| HTTP API z jednorazowym serwerem próby | 65 | [API](qa/2026-10-14-v0.8.5/api-audit.log) |
| Parser OSC i feedback Companion | 22 | [Parser](qa/2026-10-14-v0.8.5/remote-parser-audit.log) |
| Companion, unit i rzeczywiste IPC testowe | 25 | [Companion](qa/2026-10-14-v0.8.5/companion-module-audit.log) |
| Sieciowy operator, DOM/timeouts/stale state | 12 | [Network operator](qa/2026-10-14-v0.8.5/operator-network-final.log) |
| **Razem** | **2390** | |

AppStore 165 zastępuje wcześniejszy przebieg 164 z audytu mediów. Zawiera cztery nowe regresje inspekcji i jedną usuwania kamery. Native operator będący częścią UI 328 nie jest dodany osobno; 82 kontrole Monitor layout dotyczą innego zestawu układów i rozmiarów. Audyt zegara 127, dodatkowe interfejsy 394 i kamera/Cue 64 są rozpisane w tabeli, nie dodawane powtórnie. Wyniki starszych wydań nie zwiększają sumy.

## Przyczyna braku reakcji ujęć

Read-only kontrola istniejącej aplikacji pokazała rozbrojony Edit track przy około **3,75 px/s**. Poniżej progu 4 px/s kod pełnego timeline przełączał każdą ścieżkę na Canvas bez edycji ujęć, także gdy sam blok miał kilkaset pikseli szerokości. Dlatego środek i krawędzie nie reagowały. Poprzednie testy wywołujące uchwyty bezpośrednio nie obejmowały tego warunku.

W 0.8.5 wybór między blokami a overview zależy od gęstości widocznych ujęć. Budżet natywnych bloków wynosi 256 dla wszystkich widocznych/buforowanych ścieżek i utworów, plus jeden dokładnie zaznaczony blok. Działa przy każdej skali, a wybór ujęcia odbywa się na oryginalnym indeksie, nie na reprezentancie piksela overview. Środek ma natywny obszar myszy i próg ruchu 3 punkty. Obie krawędzie korzystają z tej samej stabilnej obsługi współrzędnych ekranu.

Nowe 210 kontroli obejmuje osiem pełnych okien Camera lanes, Edit track i całej setlisty przy **25, 3,75 oraz 0,1 px/s**. Zdarzenia przechodzą przez `NSApplication.postEvent → nextEvent → sendEvent` i kompletny host. Sprawdzane są: wybór wcześniej niezaznaczonego ujęcia, pierwszy klik aktywujący, podgląd bez mutacji, zakotwiczenie, obie krawędzie, przesunięcie bez zmiany długości, jitter kliknięcia, sąsiedzi różnych kamer tego samego wyjścia, magnet, ARM/edit-while-armed, Escape, dwuklik, dokładnie jeden Undo/Redo oraz L/K/strzałka po geście. Dokładne asercje liczników `+1` zachowano.

Fixture **54000 ujęć**, 18 ścieżek i trzy utwory sprawdza wspólny limit bloków i ich natywnych obszarów myszy przy 3,75 i 25 px/s. Zaznaczone ujęcie pozostaje dokładnie edytowalne, a 100 samych aktualizacji zegara nie przebudowuje kontrolek. Pozostałe cache/Core testują również długie importowane i nakładające się zakresy. Budżet kontrolek nie jest limitem liczby ujęć w projekcie.

## Ręczna weryfikacja myszy

CUA sterowało prywatnym, zarejestrowanym oknem QA z rzeczywistym CameraTimelineView/SmoothTimelineScrollView i adapterami inert. Przy **3,75 px/s** prawa krawędź zmieniła długość **2500 → 2767**, zachowując początek 250. Lewa ustawiła początek 150 i zachowała koniec 3017, zatrzymując się na poprzednim ujęciu. Środek przesunął początek **150 → 283** bez zmiany długości 2867. Następne rozciągnięcie zakończyło się dokładnie na początku kolejnego ujęcia **3200**. Licznik Undo wzrastał o jeden na gest; Preview/AUX pozostały wizualnie zachowane. Po każdym kroku sprawdzono nowy AX i screenshot.

[Opis fizycznych gestów](qa/2026-10-14-v0.8.5/timeline-mouse-physical-review.md), [dokładne stany](qa/2026-10-14-v0.8.5/timeline-mouse-physical-lowzoom.log). Ten test nie edytował projektu użytkownika. Undo/Redo i skróty mają osobną weryfikację automatyczną; nie są przedstawiane jako ręczne gesty CUA.

## Audyt pozostałych modułów i poprawki

Przegląd objął timing/scheduling/transport, aktualizacje i cache stanu aplikacji, timeline i input, projekty i setlistę, listy nazw, layout i wydzielone okna, operator/Director, audio/wideo/metadata/proxy, waveform, HTTP/OSC/MIDI, Companion oraz wszystkie Swift moduły hardware i mosty C++ ATEM/DeckLink. Szczegółowe inwentarze: [clock/hardware](qa/2026-10-14-v0.8.5/clock-hardware-audit.md), [media/network](qa/2026-10-14-v0.8.5/media-network-audit.json), [interfejsy](qa/2026-10-14-v0.8.5/additional-interface-audit.md), [camera/Cue](qa/2026-10-14-v0.8.5/camera-cue-audit.md).

- Waveform korzysta z Accelerate. Benchmark rzeczywistego pliku testowego **180 s / 4 kanały / 48 kHz / 1200 binów / 5 powtórzeń**: scalar średnio **89,71979 ms**, vector **24,39004 ms**, czyli **3,67854x**. Wszystkie szczyty i długość są dokładnie zgodne. Bufory 16384 klatek, kooperatywne anulowanie, finite-value fallback i cache pozostają. [Dane pomiaru](qa/2026-10-14-v0.8.5/waveform-performance.json). Jest to koszt analizy w tle; nie pomiar FPS ani odsłuchu.
- Spóźniona inspekcja sprawdza projekt i token bieżącego ładowania przed każdym zapisem statusu/metadanych/completion. Cztery bramkowane testy async korzystają z rzeczywistego cache inspekcji i jednorazowego MOV. Zmiana trimu bieżącego klipu zachowuje prawidłowy wynik.
- Potwierdzenie usunięcia kamery ma identyfikator projektu. Test sprawdza odrzucenie potwierdzenia w innym projekcie ze wspólnymi numerami kamer, poprawne usunięcie w bieżącym projekcie i Undo.
- Conductor aktualizuje tytuły alternatywnych ujęć bez przebudowy okien czasowych i bez utraty ARM, nonce albo zaakceptowanej odpowiedzi. Test starego kodu odtworzył błąd; nowy przeszedł testy.
- Sieciowy operator ma deadline 1800 ms obejmujący JSON body. Watchdog wykorzystuje monotoniczny czas i brak nowej publikacji przez 2000 ms; usuwa tally i nie pozwala przywrócić go zmianą kamery/języka. Nowa publikacja przywraca widok. Osobne DOM i WebKit zestawy obejmują timeout, powrót danych, PL/EN i bezpieczny tekst.
- Poprawiono natywne współrzędne hit-testu i obsługę pierwszego kliknięcia aktywującego timeline. Pasywne obserwatory głównego i wydzielonych okien mają `hitTest == nil`; test rzeczywistej hierarchii potwierdza przejście kliknięcia do zawartości i zachowanie resolwera okna.

Zachowano rozdzielenie zegara od renderowania edytora, indeksy cięć, ograniczoną dostawę stanu, kolejkę sprzętu i ciągłą szybkość AVPlayer z 0.8.3. Audyt nie wprowadza nowych okresowych seeków ani zmian domyślnego urządzenia audio. Offline test pliku Sony FX6 sprawdza ciągłość 30 s czterech kanałów i miksu, bez odtwarzania na wyjściu fizycznym.

## Naprawy środowiska testowego

Pierwszy live probe pompujący tylko RunLoop blokował dispatch NSApplication. W kolejnych eksperymentach krótkie drenaże kolejki kończyły się przed dostarczeniem konkretnego `keyDown`/`mouseUp`; log rejestrował asercję FAIL przed późniejszym handle tego samego zdarzenia. Fixture miał też wspólną historię Undo między projektami i nieaktualny ręcznie liczony punkt body po przywróceniu układu. Poprawiono event loop, ograniczone czasowo potwierdzenie dostarczenia, izolację historii, świeże współrzędne rzeczywistego body i demontaż hosta. Nie wysyła się zdarzenia ponownie i nie wywołuje uchwytów bezpośrednio.

W osobnych panelach kamery baseline projektu wykonywano przed odroczonym zapisem konfiguracji języka. Diagnostyka potwierdziła różnicę wyłącznie w `applicationSettings`; flush przed baseline zachowuje pełną asercję równości. Fixture operatora WebKit uzupełniono o istniejące produkcyjne `publishedAt`, zgodne z nowym watchdogiem. Pierwotne logi pozostały diagnostyką, poza końcową sumą. Żadnych asercji działania nie osłabiono.

## Pakiet, dokumenty i granice

`build/KosaEdit.app`: **0.8.5 (18)**, arm64, minimum macOS 14.0. Release skompilowany bez ostrzeżeń w **56,48 s**, podpis ad hoc przeszedł deep/strict verify. SHA-256 binarki: **bc9018229842dd1075bb0879ca7a59c004952d368595614bcdbd91aca93ae721**. Wszystkie **927 kluczy na język** są zgodne między JSON, strings i pakietem. Zaakceptowany master ikony i ICNS zachowano; wszystkie sześć dołączonych PDF-ów jest zgodnych z output. [Pakiet](qa/2026-10-14-v0.8.5/package-content.json), [freeze](qa/2026-10-14-v0.8.5/source-freeze.json).

Dzienniki zmian PL/EN mają po **4 strony**. Osiem stron wyrenderowano i wizualnie sprawdzono: zero clippingu, nakładania, brakujących glifów lub błędów marginesów. [PDF QA](qa/2026-10-14-v0.8.5/changelog-pdf-qa.json). Cztery istniejące podręczniki 0.8.3 i przewodniki Companion pozostają bez zmian. Schemat projektu, Companion 0.2.0 / API 0.5 / Feedback 1 są zachowane.

Istniejąca aplikacja użytkownika i jej niezapisany projekt nie były restartowane ani zmieniane. Widoczne okna należały wyłącznie do prywatnego QA. Nie połączono fizycznego ATEM, LTC, capture ani działającego Companion. Nie wykonano odsłuchu SSL 2+/MacBooka. Testy syntetyczne i offline nie potwierdzają jakości sygnału rzeczywistych urządzeń. Do użycia poprawki trzeba zapisać bieżącą pracę i ponownie uruchomić nowy pakiet.

Pozostałe możliwości ulepszeń: pomiar cache przy ponad 64 równoczesnych kluczach viewportu, wyszukiwanie w maksymalnych katalogach nazw zamiast rozwijania wszystkich pozycji oraz redukcja statycznych metadanych w poll SDK po przygotowaniu wiernego fixture/sprzętu. Nie dodano ich bez dowodu regresji lub pomiaru, aby zachować przewidywalną pracę podczas realizacji.

## English

**2390 software checks passed with zero failures in final runs.** Thirty independent suite entries are listed above; Core contains 276 tests across 34 suites. Three optional UI skips, repeated diagnostics, benchmarks, four physical CUA drags and package/PDF checks are excluded. AppStore 165 replaces the earlier 164 media-audit run. The native operator subset is already included in UI 328; separate layout, WebKit and DOM suites are distinct. No historical release totals are added.

The original complete timeline disabled mouse editing below 4 px/s even for wide shots. Sparse timelines now expose native shot bodies and edges at every scale. Dense views have an aggregate 256-block budget plus one selected exact shot across lanes and songs.210 full-window checks cover eight fixtures at 25 / 3.75 / 0.1 px/s, activation click, both edges, body movement, click jitter, no overlap, snapping, ARM, Escape, double-click, Undo/Redo and exact single-command keyboard responses. A 54000-shot fixture verifies bounded native controls and stable controls across 100 clock updates.

Actual CUA input in the complete private Edit-track window at 3.75 px/s verified right-edge extension 2500 → 2767 frames, left-edge clamping at 150, body movement 150 → 283 retaining 2867 frames, and right-edge clamping at the next cut 3200. Fresh accessibility trees/screenshots and model logs confirm the result. The user's running app/project were only inspected read-only.

Audits covered timing, scheduling, editor/cache/input, projects, setlist/names, workspace/windows, operator/Director, reference audio/video/metadata/proxies, waveform, networking/Companion and Swift/C++ hardware bridges. Fixed late media publication, stale camera deletion confirmations, stale alternative-prompt titles, native focus coordinates and passive observer hit-testing. Network operator views bound JSON-body response time and clear stale tally. Waveform analysis averaged 89.71979 → 24.39004 ms, a 3.67854x speedup on a 180-second four-channel 48 kHz fixture, with exactly matching peaks/duration. This measures background analysis, not audible output or display FPS. Existing continuous reference-audio behavior remains.

Private event fixtures now wait for actual delivery rather than asserting before queued input arrives. Undo histories and native body coordinates are isolated per fixture. Camera-panel configuration and WebKit publication baselines were corrected with all functional assertions retained. Initial failures remain diagnostic records outside final totals.

The arm64 **0.8.5 (18)** release compiled without warnings, passed strict/deep ad-hoc signature verification and matches 927 localization keys per language, the approved icon and six bundled PDF outputs. Bilingual changelogs are four pages each; all eight pages were rendered and reviewed with zero layout defects. Existing manuals and the project/API schemas remain unchanged. No physical switcher/LTC/capture/Companion integration or audible SSL 2+/MacBook test was performed. Save current work and restart the new package to load the fix.
