# KosaEdit 0.12.0 (37) - 2026-10-19

## Polski

Wydanie wdraża pięć wybranych usprawnień: kolejkę Companion, zadania mediów w tle, kontrolę ukrytego zaznaczenia, indywidualną mapę klawiatury oraz zbiorcze dopasowanie wideo. Zachowuje poprawki centrum opisów i płynności timeline.

| Obszar | W 0.11.1 (36) | W 0.12.0 (37) |
| --- | --- | --- |
| Companion | Serializacja zwykłych poleceń. | Moduł 0.4.1: STOP/DISARM przed oczekującą zwykłą pracą, TTL 2 s i odrzucanie zadań po utracie feedbacku. |
| Media i otwieranie | Część odczytów mogła blokować interfejs; zbieranie bez szczegółowego postępu. | Inspekcje z limitami, Cancel i postęp plików/bajtów; Open/Recent/Startup/Recovery dekodują projekt w tle. |
| Ukryte zaznaczenie | Wybrane poza widokiem ujęcia trudniej było rozpoznać. | Licznik zaznaczonych/ukrytych/utworów, Show selected i Remove hidden from selection. |
| Skróty | Stałe klawisze timeline i grupy modyfikatorów opisów. | Custom timeline shortcuts: 36 akcji, konflikt/rezerwacje, Default/Reset i import/eksport preferencji. |
| Dopasowanie audio/wideo | Osobna analiza wybranego utworu. | Jeden odczyt koncertu dla grupy utworów, sprawdzenie każdej propozycji i wspólne Apply z jednym Undo. |

### Companion 0.4.1: priorytet i ważność
STOP / DISARM usuwa wcześniejsze niewysłane zwykłe polecenia i wykonuje się po aktywnym HTTP. Naciśnięcia zrobione później mogą działać normalnie; identyczne oczekujące STOP/DISARM współdzielą wynik bez przedłużania TTL. Limit wynosi 32 polecenia łącznie z aktywnym. TTL 2 s liczy się od naciśnięcia, także podczas rozwijania zmiennych. Brak/nieaktualny feedback i zmiana połączenia odrzucają niewysłane zadania, bez odtwarzania po reconnect. Wysłane żądanie nadal może się zakończyć; TTL i STOP nie cofną jego skutków. Zaimportuj pakiet 0.4.1, aby uzyskać tę kolejkę. API 0.7 / Feedback 1 i ID akcji pozostają zgodne.

### Widoczna praca mediów i dokumentu
Inspekcje mają dwa zadania równoległe, cache 24 źródeł, limit całkowity 20 s i 15 s dla ffprobe inspekcji. Dłuższa konwersja i analiza dźwięku mają własny postęp. Find missing media in folder… i Collect portable project… udostępniają Cancel. Zbieranie raportuje pliki/bajty i bieżącą nazwę, sprawdza dostępne miejsce, kopiuje porcjami i publikuje kompletny nowy folder po sukcesie; anulowanie/błąd usuwa częściowy katalog, bez nadpisania istniejącego celu. Open, Recent, Startup i Recovery korzystają z odczytu w tle z Cancel, stanem Reading recovery… i ochroną przed spóźnioną podmianą dokumentu. Start przywraca zapamiętaną pozycję z zatrzymanym/rozbrojonym transportem.

### Zaznaczenie i własna klawiatura
Selection > Show selected odkrywa tory i przewija do wyboru, a przy ujęciu z innego utworu włącza Whole setlist bez zmiany bieżącego utworu realizacji. Nie przestawia zegara. Remove hidden from selection usuwa tylko członkostwo ukrytych elementów, bez kasowania ujęć. Sprawdź licznik przed grupową edycją.

W Preferences > Keyboard shortcuts > Custom timeline shortcuts wybierz akcję, Key i modyfikatory. Konflikt wskazuje zajętą akcję, a zarezerwowane kombinacje są odrzucane. Default dotyczy jednej akcji, Reset timeline shortcuts całej mapy. Export user preferences… / Import user preferences… i zapis konfiguracji projektu zachowują mapę. Fokus, zwykła edycja tekstu i ograniczenia LTC/REC/ARM pozostają; duży podgląd używa własnych klawiszy wstecz/pauza/w przód.

### Jeden koncert, kilka referencji
Reference media lub Preferences > Match video by audio > Match video to whole setlist… otwiera kolejkę. Wybierz pełny koncert/proxy i utwory z przypisanym audio do odsłuchu, ustaw odcinek 4-90 s względem In każdego klipu i użyj Analyse selected songs. Błąd jednego utworu nie blokuje wyników pozostałych. Preview candidate jest wymagane dla każdej wybranej propozycji; zmiana kandydata zeruje sprawdzenie. Apply reviewed selection zapisuje przyjętą grupę w jednym Undo. Czasy utworów, ujęcia, markery i audio pozostają bez zmian; projekt/sesja/pliki/uprawnienia są ponownie sprawdzane. Wyniki są chwilowe; zaakceptowany projekt zapisz Cmd+S.

Sześć PDF PL/EN opisuje nowe działania i zachowuje wcześniejsze możliwości. Schemat projektu 1 pozostaje zgodny; starsze preferencje otrzymują domyślne klawisze. Wyniki oprogramowania należą do osobnego raportu wydania, a odbiór docelowego sprzętu/sieci pozostaje osobnym testem. Wydanie nie deklaruje nowych pomiarów FPS ani fizycznego opóźnienia miksera.

## English

This release implements five selected improvements: Companion command scheduling, background media work, hidden-selection control, an individual keyboard map and batch video matching. Description-workspace and timeline-smoothness fixes remain.

| Area | In 0.11.1 (36) | In 0.12.0 (37) |
| --- | --- | --- |
| Companion | Serialized ordinary commands. | Module 0.4.1: STOP/DISARM ahead of waiting ordinary work, TTL 2 s and stale/offline command rejection. |
| Media and opening | Some reads could block the interface; collection lacked detailed progress. | Bounded inspections, Cancel and file/byte progress; Open/Recent/Startup/Recovery decode projects in the background. |
| Hidden selection | Selected shots outside display scope were harder to recognize. | Selected/hidden/song counts, Show selected and Remove hidden from selection. |
| Shortcuts | Fixed timeline keys and description modifier groups. | Custom timeline shortcuts: 36 actions, conflicts/reservations, Default/Reset and preferences import/export. |
| Audio/video matching | Analysis for one selected song. | One concert read for several songs, individual candidate review and one-Undo batch Apply. |

### Companion 0.4.1: priority and lifetime
STOP / DISARM discard earlier unsent ordinary commands and run after the active HTTP request. Later ordinary presses can run normally; identical waiting STOP/DISARM presses share a result without extending TTL. The limit is 32 commands including the active request. TTL 2 s starts at the button press, including variable resolution. Lost/stale feedback or connection changes reject unsent work without replay after reconnect. An already dispatched request may still finish; TTL and STOP cannot recall its effects. Import package 0.4.1 to receive this queue. API 0.7 / Feedback 1 and action IDs remain compatible.

### Visible media and document work
Inspections have two parallel workers, a 24-source cache, a 20 s overall deadline and 15 s for ffprobe inspection. Longer conversion and soundtrack analysis have their own progress. Find missing media in folder… and Collect portable project… offer Cancel. Collection reports files/bytes and the current name, checks available capacity, copies in chunks and publishes a complete new folder on success; cancellation/failure removes staging without overwriting an existing destination. Open, Recent, Startup and Recovery use a cancellable background reader, Reading recovery… status and stale-result guards. Startup restores remembered position with transport stopped/disarmed.

### Selection and individual keys
Selection > Show selected reveals lanes and scrolls to the selection; a shot from another song switches the display to Whole setlist without changing the current/live song. It does not seek the clock. Remove hidden from selection removes membership only, never shots. Check the counts before group editing.

In Preferences > Keyboard shortcuts > Custom timeline shortcuts, choose an action, Key and modifiers. Conflicts name the occupied action; reserved combinations are rejected. Default covers one action; Reset timeline shortcuts covers the map. Export user preferences… / Import user preferences… and project configuration retain it. Focus, native text editing and LTC/REC/ARM limits remain; large video preview uses the custom reverse/pause/forward keys.

### One concert, several references
Reference media or Preferences > Match video by audio > Match video to whole setlist… opens the queue. Choose a full concert/proxy and songs with listening audio, set a 4-90 s section relative to each clip In and use Analyse selected songs. One failed song does not block other results. Preview candidate is mandatory for each intended candidate; choosing another candidate resets review. Apply reviewed selection saves the accepted group in one Undo. Song timing, shots, markers and audio stay unchanged; document/session/files/permissions are rechecked. Results are temporary; save the accepted project with Cmd+S.

Six bilingual PDFs explain the changes and retain previous workflows. Project schema 1 remains compatible; older preferences use default keys. Software results belong to the separate release report; physical hardware/network acceptance remains a separate test. This release does not claim new FPS or physical-switcher latency measurements.
