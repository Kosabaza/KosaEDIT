# KosaEdit 0.9.7 (26) - zmiany względem 0.9.6

15 października 2026 / 15 October 2026.

## Polski

- **HyperDeck:** niezależne połączenie Ethernet/TCP, domyślnie 9993. Stan urządzenia, TC, nośnik i klipy; Play/Pause/Stop, szybkość, pętla, klatkowanie/jog/shuttle, cue/seek oraz Record potwierdzany odczytem. Ograniczenia wynikają z możliwości modelu. Połączenie i follow są jawne; projekt nie uruchamia sprzętu. Oddzielne mapowanie klatek aplikacji na timeline/klip HyperDeck, domyślny dryf 8 klatek/korekta 2 s, nigdy Record przez follow. Ręczny transport, nagranie, disconnect i nowy dokument kończą synchronizację. Disconnect nie zatrzymuje sprzętowego nagrania.
- **Operator:** zielony pasek przygotowania przyszłego ujęcia i pełny czerwony dla aktywnego, natywnie i na tablecie. Widoczność osobna od liczbowego Countdown; zakres 1-120 s, domyślnie 15 s, zapisany z projektem. Pełna kolejka wszystkich kamer pozostaje dostępna.
- **Mały edytor:** Alternative camera oraz wyprzedzenie wyboru dla Program po dwukliku. Domyślnie 5 s, brak odpowiedzi używa planowanej kamery. Enter zapisuje cały szkic, Escape/Cancel odrzuca.
- **Timeline:** Follow zawsze widoczne, oddzielne aktualizowanie podświetlenia, odświeżanie tłumaczeń przez rewizję i ponowne wykorzystanie przygotowanych danych przy zmianie rozmiaru. Bez niezweryfikowanej obietnicy procentowego przyspieszenia.
- **Jedne Preferences:** Cmd+, / Workspace > Preferences…; 18 sekcji w 4 grupach z wyszukiwaniem EN/PL i słowami kluczowymi. Timeline and playback zawiera widok, tory 36-120 pkt, zoom, snapping/beat/ripple i szybkość 0,25x-8x. Workspace wbudowane, Keyboard shortcuts to przewodnik. Director zoom współdzielony z oknem; Output control dostępny w Switcher.
- **Dopasowanie wideo po audio:** fragment 4-90 s muzyki z tego samego wykonania porównywany z pierwszą ścieżką audio wideo do 6 h. Praca w tle, anulowanie, ograniczony cache fingerprintów i opcjonalne dekodowanie FFmpeg. Similarity nie jest prawdopodobieństwem; Tentative wymaga ręcznej oceny. Obowiązkowy wyciszony Preview i jawne Apply zmieniają wyłącznie przypisanie wideo z Undo, zachowując audio, TC i ujęcia. Nieaktualne pliki/kontekst nie są zatwierdzane.
- **Dokumentacja:** pełne manuale, Companion i changelogi PL/EN. Historia wcześniejszych wydań zachowana. Schemat 1, Companion 0.2.0 / API 0.5 / Feedback 1 oraz zaakceptowana ikona pozostają.

## English

HyperDeck gains separate TCP control, observed state and confirmed recording, plus explicit per-connection playback following with project/clip anchors. It never starts Record through follow and never auto-connects on project opening. Native/tablet operators gain saved 1-120 s preparation bars, and Program quick editing exposes alternative-camera notice with a five-second default and scheduled fallback.

Timeline Follow remains visible while highlighting, resize reuse and translation revisions reduce repeated work. Unified searchable Preferences groups 18 sections and embeds workspace/playback/shortcut controls. Audio matching proposes video segments from 4-90 s of the same performance's music and up to 6 h of video audio; required muted preview and explicit Apply preserve audio, timecode and shots. Scores are not probabilities or frame-accuracy guarantees.

[Raport testów / Test report](TEST_REPORT_0.9.7.md) separates software validation from physical HyperDeck/ATEM/LTC/capture and listening acceptance. The six bilingual PDFs retain the complete earlier feature/history reference. No dedicated remote HyperDeck or audio-matching actions are added to Companion 0.2.0 / API 0.5 / Feedback 1.
