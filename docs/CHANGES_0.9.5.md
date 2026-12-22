# KosaEdit 0.9.5 (24) — zmiany względem 0.9.4

14 października 2026 / 14 October 2026.

## Polski

- **LTC do WAV:** zapis rzeczywiście odebranego kanału wejścia, z osobnym Start/Stop i wyborem nowej lokalizacji. Sygnał jest pobierany z działającego monitora LTC i nie jest odtwarzany przez głośniki.
- **Osobne audio z timecodem:** wybór urządzenia, pierwszego kanału i mono/pary stereo. Niezależne Start/Stop, PCM24 z natywną częstotliwością wejścia, WAV/BWF z TC pierwszej próbki, iXML z fps/DF/zegarem oraz opisem projektu/utworu w bext. Zapis przełączeń REC nie steruje tym nagraniem. Zmiany zegara mają osobny dziennik JSON; duże pliki przechodzą do RF64. Istniejących plików nie nadpisuje się. Zamknięcie aplikacji czeka na domknięcie zapisów.
- **Automatyczne dopasowanie WAV do timeline:** ukończone niezależne audio otrzymuje właściwy TC oraz zakres źródłowy In/Out w każdym pokrytym utworze. Przy pustej setliście tworzy utwór nazwany jak plik. Fragmenty 1× w przód są dopasowywane; pozostałe zakresy, konflikty istniejącego audio i skoki mają raport oraz możliwość ponownego przypisania. Jeden Undo, zapis offsetów z projektem i przesuwanie klipu razem z utworem.
- **Follow LTC:** działające wejście i świeży TC są ponownie wykorzystywane przy włączaniu Follow. Łagodne powiadomienia CoreAudio podczas otwierania USB nie powodują zerwania poprawnego wejścia. Wybór urządzenia nie zmienia systemowego domyślnego wejścia ani częstotliwości karty.
- **Prawidłowa podmiana projektu:** nowa sesja dokumentu odświeża cały natywny timeline, kasuje poprzednią selekcję i odrzuca opóźnione odczyty oraz ujęcia z poprzedniego dokumentu, także przy identycznych UUID. Statusy nagrań mają własne identyfikatory żądań i nie wracają po zmianie projektu.
- **Nowy projekt:** dziesięć kamer, pusta setlista, włączony mikser wirtualny.
- **Setlista:** opis i osiem etykiet kolorystycznych utworu, zapisywane z projektem; kolory są widoczne w nagłówkach całego timeline i w setliście. Opis bieżącego utworu można wyświetlić operatorowi/reżyserowi/tabletowi i ukryć w konfiguracji widoków.
- **Waveformy wszystkich utworów:** wspólny cache dekoduje pliki szeregowo w tle i ogranicza pamięć pików do około 4 MiB. Pliki LTC nie są traktowane jako odsłuch muzyczny.
- **Nawigacja podczas odtwarzania:** dwuklik utworu oraz „Go to song” przesuwają znacznik do początku przy ręcznym odtwarzaniu, zachowując kierunek i prędkość JKL. LTC LOCK, zapis przełączeń oraz zajęte I/O nadal blokują ręczny skok.
- **Czytelniejszy timeline:** brak pustego komunikatu o nieprzypisanym reference video.
- **Panele:** przeciąganie za tytuł/uchwyt, poprawne pozycje przed i za sąsiadem, grupy w osobnych oknach oraz anulowanie starego drag po podmianie układu. Obszar przycisku zwijania wynosi 30×28 punktów.
- **Dokumentacja:** pełne podręczniki, Companion i dzienniki zmian PL/EN. Schemat projektu 1, Companion 0.2.0 / API 0.5 / Feedback 1 oraz zaakceptowana ikona 3D pozostają zgodne.

## English

Received LTC can be recorded to a chosen WAV using independent Start/Stop, without monitoring the signal through speakers. A separate selected-input recorder writes mono/stereo 24-bit PCM at the device's native sample rate. Its WAV/BWF metadata describes the first sample's timecode, iXML supplies fps/DF/clock information, and bext describes the project/song. Switch-change REC does not control audio REC. Clock changes have a JSON sidecar; large files promote to RF64, existing files are not overwritten, and quitting waits for file finalization.

Follow LTC reuses an already validated monitor and recent decoded timecode, with USB startup notifications checked against the actual live device format. Document-session identities refresh the native timeline and reject old clock/cue/recording callbacks even when project/scene IDs are reused. New projects start with ten cameras, no songs and the virtual switcher enabled.

Songs gain saved descriptions and eight color labels. Whole-setlist waveforms share a serial background cache; current-song descriptions are configurable in operator/director/tablet views. Double-click and Go to song seek during internal playback while retaining JKL direction/speed. Missing reference video no longer adds an import notice to the timeline. Native panel title/grip dragging and insertion across docks/floating groups are corrected, with 30×28-point collapse buttons. Six bilingual PDF publications are updated.

[Raport testów / Test report](TEST_REPORT_0.9.5.md). Scarlett 4th-generation, physical ATEM/capture and listening acceptance require the user's hardware trial. The independent audio recorder also places valid forward-1× sample-mapped sections on the timeline, with per-song source In/Out, preserved existing audio, explicit replacement and clear reports for unsupported or unmapped sections. BWF metadata retains its first-sample scope.
