# KosaEdit 0.9.3 (22)

14 października 2026. Zmiany względem 0.9.2 (21).

- **Utwory z WAV z LTC:** File i setlista otwierają importer wielu plików, maksymalnie 128. Odczyt dotyczy sygnału LTC w audio, z automatycznym lub jawnym kanałem, według fps projektu. Analiza działa w tle z postępem i anulowaniem; nazwa pochodzi z nazwy pliku.
- **Podgląd przed importem:** każdy utwór ma edytowalną nazwę, początek TC i długość w klatkach. Zatwierdzenie całego zestawu to jeden Undo/Redo. Kolizje i wyjście poza dobę TC są odrzucane. Niepoprawny wiersz można usunąć jawnie; nie ma cichego pomijania ani przesuwania utworów.
- **Kontrola źródła:** dekoder uwzględnia pozycję pierwszej klatki LTC w pliku. Sprawdza ciągłość, kanały, fps i drop frame, skoki, przerwy, powtórzenia, końcową ciszę oraz zmieniony/uszkodzony plik. Obsługuje PCM/float WAV, WAVE_EXTENSIBLE i RF64. Dwa poprawne kanały LTC wymagają wyboru operatora.
- **Wyłącznie LTC:** importowany WAV jest opisem pochodzenia timecodu i nie trafia do odtwarzacza. Oryginalna ścieżka, kanał, fps i odczytany TC zapisują się z projektem również po ręcznym przesunięciu utworu. Schemat projektu 1 i starsze pliki pozostają zgodne.
- **Nagranie audio utworu:** nowa sekcja w Setlist manager oraz Reference media umożliwia dodanie, zastąpienie, ponowne podłączenie lub usunięcie osobnego pliku muzyki. Początek odsłuchu to aktualny początek utworu; długość utworu i zakres wideo pozostają takie same.
- **Źródło odsłuchu:** Automatic preferuje przypisane audio; można jawnie wybrać Song audio recording albo Reference video audio. Przy wideo osobny odtwarzacz obsługuje muzykę, bez podwójnego odsłuchu. Mute, głośność, wyjście audio i JKL są wspólne. Prędkość do 8× zależy od możliwości kodeka; wstecz dźwięk jest wyciszony.
- **Ciągłe odtwarzanie i relink:** odtwarzacz audio nie wykonuje okresowych korekt prędkości ani seeków przy zwykłym dryfcie. Obsłużono brak pliku, błąd dekodera także przy pauzie, zmianę źródła, oczekujący seek oraz ponowne podłączenie tej samej ścieżki. Nieaktualny wynik analizy po zmianie projektu/utworu jest odrzucany.
- **Dokumentacja PL/EN:** pełne podręczniki, przewodniki Companion i dzienniki zmian opisują importer, odsłuch, zapis i granice działania, z diagramami. Companion 0.2.0 / API 0.5 / Feedback 1 zachowuje dotychczasowy kontrakt.

Media są linkowane, nie kopiowane do projektu. Import WAV LTC nie uruchamia fizycznego odbioru LTC ani serwera. Próby programowe opisuje [raport testów](TEST_REPORT_0.9.3.md); odsłuch na rzeczywistym wyjściu pozostaje warunkiem akceptacji w pracy.

## English

WAV files containing audio LTC can create songs in one atomic batch. Select a channel or automatic detection, review filename-derived names, start timecodes and frame durations, then import with one Undo. Continuity, format/FPS/drop-frame, overlaps and day boundaries are checked. Scanning runs off the UI thread with progress and cancellation; LTC-only sources are saved as provenance and never assigned as listening media.

A separate audio recording can now belong to a song alongside reference video. Attach, replace/relink or remove it in Setlist manager or Reference media. The persisted listening selector chooses song audio or video audio exclusively, sharing output, mute, volume and JKL. Playback starts at the current song boundary and is limited by the song/file duration; no independent audio In/Out is provided. Missing or failed recordings require relink rather than an automatic fallback to video sound.

Continuous audio playback preserves commanded speed without recurring drift seeks. Same-path relink, paused seeks/readiness, decoder failure and stale asynchronous imports are covered. Legacy schema1 projects and the existing Companion/API contract remain compatible. All six bilingual PDF references are updated; physical audible acceptance is separate from software testing.
