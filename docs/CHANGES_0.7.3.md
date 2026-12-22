# KosaEdit 0.7.3 (12)

13 października 2026 / 13 October 2026

## Polski

Timeline szybciej przejmuje klawiaturę po kliknięciu, nazwy kamer można edytować od razu, a widoki operatorów skupiają się na jednej kamerze. Projekt zachowuje teraz konfigurację stanowiska i odsłuchu referencyjnego.

### Timeline i nazwy kamer

- Kliknięcie ścieżki, linijki, ujęcia lub etykiety kamery od razu nadaje fokus J/K/L i strzałkom. Obwódka oraz podpowiedź pokazują aktywne miejsce klawiatury. Pola tekstowe, kontrolki, scrollbary, podgląd wideo i pozostałe okna zachowują własną obsługę.
- Kolejne osobne naciśnięcia strzałek zachowują każdy krok także przed i pomiędzy opóźnionymi potwierdzeniami zegara. Lewo/prawo zmienia klatkę, góra/dół przechodzi do poprzedniego/następnego początku ujęcia. Follow LTC i REC przełączeń nadal blokują ręczną nawigację.
- Zaznaczenie ujęcia nie wykonuje seek i pozostaje dostępne w Inspector po automatycznej zmianie utworu. Sterowanie głowicą jest osobną operacją.
- Dwuklik nazwy lub ołówek w Cameras i Inspector oraz menu Rename camera przy etykiecie timeline uruchamiają szybką edycję. Enter zatwierdza, Escape anuluje. Puste nazwy są odrzucane; zatwierdzenie daje jeden Undo, także przy ARM, bez rekonfiguracji wyjść ani zmiany ID, input ID i przypisań ujęć.

### Operator i projekt

- Okno operatora i zwykły widok na tablecie pokazują wybraną kamerę, jej opisy ujęć i wyjścia oraz markery. Usunięto bank i statusy pozostałych kamer oraz wspólne wskaźniki ARM/LTC. Jawny tryb web `control=1` zachowuje sterowanie realizatora.
- Save/Cmd+S zapisuje IP miksera, tryb próby, token i porty HTTP/OSC, wejście LTC po trwałym UID i kanale, urządzenia/format capture, odsłuch referencyjny, widoki i filtry, preferencje oraz panele i geometrię okien. Zapis obejmuje ostatnią edycję pola i resize; zmiany trafiają także do odzyskiwania.
- Projekt zachowuje własne ścieżki FFmpeg/ffprobe. Wykonanie wymaga wcześniejszego wyboru i zaufania na tym Macu. Ścieżki z innego stanowiska pozostają wskazówkami; do ponownego Choose FFmpeg aplikacja korzysta z narzędzi dołączonych lub domyślnych.
- Wczytanie przywraca konfigurację, wybrany utwór i głowicę, pozostawiając zegar zatrzymany przy 1x i automatykę rozbrojoną. Serwer, capture i MIDI wymagają jawnego uruchomienia. Sam monitor LTC może wrócić na dostępne wejście przy zgodzie macOS na mikrofon.
- Brak urządzenia o zapisanym trwałym ID wymaga świadomego wyboru, bez użycia przypadkowej karty. Nowy projekt dostaje świeży token. Projekty starszych wersji nadal się otwierają; opcjonalne ustawienia wykorzystują naturalny JSON w schemacie projektu 1.

### Odsłuch wideo i proxy

- Audio output wybiera wyjście tylko dla AVPlayer, bez zmiany domyślnego urządzenia macOS i wejścia LTC. Mute/Unmute oraz Volume 0-100% są dostępne w panelu i dużym wideo, a ich ustawienia są zapisywane z projektem. Brak wybranego wyjścia wycisza odsłuch do świadomego wyboru; wstecz audio zawsze jest wyciszone.
- Odtwarzacz włącza wszystkie ścieżki audio i sumuje je z wzmocnieniem 1/N. Proxy ProRes zachowuje wszystkie ścieżki jako osobne PCM16, w tym cztery mono 48 kHz materiału Sony FX6.
- Recreate playback proxy tworzy nowy plik, aby odbudować starszy proxy bez dźwięku. Nie nadpisuje poprzedniego proxy ani oryginału. Odsłuch na wybranym urządzeniu wymaga próby operatora; testy programowe nie potwierdzają toru fizycznego.

Moduł Companion pozostaje 0.1.0, API 0.4 / Feedback 1. Po otwarciu innego projektu sprawdź port/token połączenia i linki operatorów. Nazwy zmieniają podpisy feedbacku, a stałe ID kamer zachowują działanie istniejących akcji. Wyniki testów są w osobnym raporcie wersji; nie są potwierdzeniem odbioru ATEM, generatora LTC ani karty capture.

## English

Timeline keyboard focus now responds immediately to clicks, camera names support quick editing, and operator displays concentrate on one camera. Projects now retain workstation configuration and reference audio settings.

- Clicking a track, ruler, shot or camera label focuses J/K/L and arrows, with a visible focus frame and hint. Text fields, controls, scrollbars, video and other windows retain their keyboard handling. Separate rapid arrow presses preserve every step despite delayed clock updates.
- Shot selection is independent from seeking and remains editable after automatic song changes. Camera-name editing uses double-click, a pencil or Rename camera, with Return/Escape and one Undo/Redo even while armed. Stable IDs, input mappings and timeline assignments remain unchanged; names do not reconfigure outputs.
- Native and ordinary tablet operator views show the selected camera's instructions and output usage plus song markers. They omit other-camera status and shared ARM/LTC indicators; explicit web control mode remains available.
- Save/Cmd+S retains switcher/network configuration, stable LTC and capture device selections, reference audio, view/filter preferences, workspace and window geometry, selected song and playhead. It includes the latest field edit or resize, and recovery includes configuration changes.
- Custom FFmpeg/ffprobe paths are retained, but only tools previously selected and trusted on this Mac can run. Paths from another workstation remain hints; bundled or default tools are used until Choose FFmpeg is selected again.
- Opening a project restores settings while keeping playback stopped at 1x and automation disarmed. Network, capture and MIDI require explicit start actions. LTC monitoring alone may resume on the available selected input when microphone access is authorized. Missing stable IDs do not select unrelated devices. New projects receive fresh tokens; legacy schema-1 projects remain compatible.
- Audio output routes only the reference player. Mute/Unmute and 0-100% Volume are saved with the project. An unavailable output leaves playback muted until explicitly changed; reverse playback is always silent. Every audio track is enabled and mixed at 1/N gain. ProRes Proxy retains all tracks separately as PCM16, including four mono 48 kHz FX6 tracks. Recreate playback proxy writes a new file without replacing the old proxy or original.

Companion remains module 0.1.0, API 0.4 / Feedback 1. Check the connection port/token and operator links after changing projects. Updated feedback names preserve stable camera actions. Software verification and physical ATEM/LTC/capture acceptance remain separate; see the version's test report for results.
