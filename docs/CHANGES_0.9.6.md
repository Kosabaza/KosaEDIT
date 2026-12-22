# KosaEdit 0.9.6 (25) - zmiany względem 0.9.5

14 października 2026 / 14 October 2026.

## Polski

- **Kompaktowe LTC i Network:** szerokość od 430 pkt, albo co najmniej 320 pkt przy wysokości do 180 pkt, włącza układ poziomy: status/timecode/porty po lewej, mniejsze przyciski i konfiguracja po prawej. Przy węższym panelu bocznym pozostaje pionowy układ i przewijanie. Niepotrzebne odstępy w dolnym docku są ograniczone; ustawienia położenia i rozmiaru nadal zapisują się z workspace/projektem.
- **Równe kafelki wyjść:** Program, Preview i AUX mają 84 pkt wysokości, dwuwierszową nazwę, pełną podpowiedź i zarezerwowany wiersz ikon REC/przejścia. Nazwa ani status nie rozciągają kafelka.
- **Naprawiony Start Capture:** aktywna kamera/USB bez przypisanego audio może nagrywać sam obraz. Nowe **No audio · video only** wyłącza ścieżkę audio świadomie również na źródłach z dźwiękiem/DeckLink. Przycisk/status dopasowują się do trybu: Record video… i Waiting for video/Recording video albo Record video + audio….
- **Zachowany zapis A/V:** wybrane lub osadzone audio nadal wymaga poprawnych próbek. Brak początkowych próbek ma timeout i błąd; utrata po starcie kończy zdrowy fragment z jawnym powodem. Nie ma niejawnego pomijania wybranego dźwięku. Kodeki, zakres kanałów, znaczniki czasu, no-overwrite i finalizacja pozostają.
- **Ochrona dokumentu:** kolejne Start/Stop są blokowane podczas zajętego/finalizowanego zapisu. Opóźniony wybór MOV i callback starej sesji nie uruchamia ani nie zmienia nagrania w nowym projekcie, również przy tym samym UUID.
- **Dokumentacja:** sześć zaktualizowanych PDF PL/EN, zachowana historia wydań i wcześniejsze funkcje. Companion 0.2.0, API 0.5 / Feedback 1, schemat projektu 1 oraz zaakceptowana ikona bez zmiany.

## English

LTC input and Network server adapt to actual panel width: at 430 pt or wider, or at least 320 pt wide and at most 180 pt high, status/timecode/ports appear alongside compact controls; narrow or tall side panels retain a readable vertical scrollable layout. Program, Preview and AUX tiles share an 84 pt height with two-line names, full tooltips and reserved status-icon space.

Capture can record a true video-only MOV when a camera/USB source has no assigned audio input, or when **No audio · video only** is selected explicitly. The local button/status reflect the mode. Configured/embedded audio remains required for A/V: initial absence fails after the configured timeout, and later loss finalizes the accepted prefix with a visible reason. No silent fallback discards selected audio. Original encoding/timestamp/finalization rules are retained; document-session guards reject stale save dialogs and recording callbacks, including reused project UUIDs.

All six bilingual PDFs are updated. [Raport testów / Test report](TEST_REPORT_0.9.6.md) records software checks. Physical capture, listening and network acceptance remain separate production trials; the user's existing running application and hardware are not touched by the software tests.
