{-# OPTIONS --safe #-}

-- The site: for a build date, the content of every page and the
-- document it is rendered to.

module Site.Pages where

open import Data.Bool.Base using (Bool; if_then_else_; not)
open import Data.List.Base as L using (List; []; _∷_; [_]; map; concatMap)
open import Data.Maybe.Base using (Maybe; just; nothing; maybe)
open import Data.Nat.Base using (ℕ; _≡ᵇ_)
open import Data.Nat.Show using (show)
open import Data.Product.Base using (_×_; _,_)
open import Data.String.Base as S using (String; _++_; unlines)
open import Function.Base using (_∘_)

open import Html
open import Html.Escape using (escape)
open import Html.Render using (render)
open import Site.Date
open import Site.Ids
open import Site.Types
open import Site.Util using (_==_; andList; sortBy; filterᵇ)
open import Site.Bibliography
open import Content.Talks using (allTalks; coauthorTalks)
open import Content.Software using (projects; archive)
open import Content.Prose
open import Content.People using (andWho)
open import Content.Publications using (pub)
open import Site.Signature using (signature)

------------------------------------------------------------------------
-- Talks

module _ (today : Date) (x : Talk) where
  open Talk x

  -- The event's name, linked to its page when there is one.
  eventRef : Inlines
  eventRef = maybe (λ u → a (ext u) event) (t event) site

  upcoming : Bool
  upcoming = today ≤ᵈ start when

  -- Built as a record expression, so that its heading is known without
  -- knowing the build date (Site.Properties relies on this).
  -- `shown` writes the date in the margin.
  talkEntry : (When → String) → Entry
  talkEntry shown = entry (stamp (iso (start when)) (shown when)) nothing (just (t title)) line []
    where
    joint : List Person → Inlines
    joint [] = []
    joint ps = t " Joint work with " · andWho ps · t "."
    line =
      eventRef · maybe (t ", " ·_) [] detail · t (", " ++ place) · maybe (t ", " ·_) [] remark · t "."
      · (if upcoming then t " " · it "Upcoming." else [])
      · maybe (λ p → t " Presented by " · andWho (p ∷ []) · t ".") [] speaker
      · joint coauthors
      · maybe (λ c → t " " · c) [] credit
      · maybe (λ f → t " " · a (asset f) "Slides" · t ".") [] slides
      · maybe (λ u → t " " · a (ext u) "Slides" · t ".") [] slidesUrl

  -- The sentence for the home page, in the right tense.
  talkNews : News
  talkNews = news (start when) sentence
    where
    inCity = maybe (λ c → t (" in " ++ c)) [] city
    sentence =
      if upcoming
      then t "Speaking at " · eventRef · inCity · t (" on " ++ topic ++ ".")
      else t "Spoke at " · eventRef · inCity · t (" on " ++ topic ++ ".")

-- Consecutive talks grouped by year.
byYear : List Talk → List (ℕ × List Talk)
byYear [] = []
byYear (x ∷ xs) with byYear xs
... | (y , ys) ∷ gs = if yr ≡ᵇ y then (y , x ∷ ys) ∷ gs else (yr , [ x ]) ∷ (y , ys) ∷ gs
  where yr = year (start (Talk.when x))
... | [] = (year (start (Talk.when x)) , [ x ]) ∷ []

talksBody : Date → List Block
talksBody today =
  concatMap (λ (y , ts) → h2 (t (show y)) ∷ entries (map (λ x → talkEntry today x showWhenShort) ts) ∷ []) (byYear allTalks)
  L.++ h2 (t "Presented by co-authors")
  ∷ entries (map (λ x → talkEntry today x showWhenShortYear) coauthorTalks) ∷ []

------------------------------------------------------------------------
-- Home

otherNews : List News
otherNews = news (20 jul 2026) (appeared glivenko) ∷ []

-- Events attended without a talk: announced under "Upcoming" until the
-- day they start, never listed under "Recent" (the CV keeps them).
attending : List News
attending = news (14 jan 2027)
  (t "Attending " · a koreaLogicDay "Korea Logic Day 2027" · t " in Seoul (14–15 January).") ∷ []

-- How many past items the home page shows.
recentMax : ℕ
recentMax = 5

allNews : Date → List News
allNews today = map (talkNews today) allTalks L.++ otherNews

dated : News → Margin × Inlines
dated n = stamp (iso (News.at n)) (showShortYear (News.at n)) , News.body n

-- Still to come (from today on), soonest first.
upcomingNews : Date → List (Margin × Inlines)
upcomingNews today =
  map dated (sortBy (λ m n → News.at m ≤ᵈ News.at n)
              (filterᵇ (λ n → today ≤ᵈ News.at n) (attending L.++ allNews today)))

-- Already happened, newest first, at most recentMax.
recentNews : Date → List (Margin × Inlines)
recentNews today =
  map dated (L.take recentMax
    (sortBy (λ m n → News.at n ≤ᵈ News.at m)
      (filterᵇ (λ n → not (today ≤ᵈ News.at n)) (allNews today))))

-- Both headings are always present (whether a section is empty is
-- decided inside the block), so the anchors do not depend on the date.
homeBody : Date → List Block
homeBody today =
  intro L.++ ( h2 (t "Upcoming") ∷ timeline (t "Nothing scheduled at the moment.") (upcomingNews today)
             ∷ h2 (t "Recent") ∷ timeline [] (recentNews today)
             ∷ h2 (t "Education") ∷ education
             ∷ h2 (t "Contact") ∷ inlineList contactItems ∷ [])

------------------------------------------------------------------------
-- Publications

publicationsBody : List Block
publicationsBody =
    para (t "All entries as one file: " · a bibtex "BibTeX" · t ", " · a biblatex "biblatex" · t ".")
  ∷ section "Published" isPublished L.++ section "Under review" isSubmitted L.++ section "Reports" isReport
  where
  section : String → (PubId → Bool) → List Block
  section heading keep with filterᵇ keep byLabel
  ... | [] = []
  ... | is = h2 (t heading) ∷ entries (map pubEntry is) ∷ []

------------------------------------------------------------------------
-- Software

softwareBody : List Block
softwareBody =
  h2 (t "Active projects")
  ∷ concatMap (λ p → h3 (a (ext (Project.repo p)) (Project.name p)) ∷ para (Project.about p) ∷ []) projects
  L.++ h2 (t "Archived or superseded")
  ∷ ul (map item archive)
  ∷ []
  where
  item : Archived → Inlines
  item x = bold (a (ext (Archived.repo x)) (Archived.name x) · t ":")
         · t (" " ++ Archived.note x ++ ", superseded by ")
         · tt (Project.name (Archived.successor x)) · t "."

------------------------------------------------------------------------
-- The site

body : Date → Page → List Block
body today home         = homeBody today
body today research     = researchBody
body today publications = publicationsBody
body today talks        = talksBody today
body today teaching     = teachingBody
body today software     = softwareBody
body today cv           = cvBody
body today contact      = contactBody

-- The home page's title is set as an inference rule:
-- research areas above the line, the name below, the affiliation as its label.
premisesOf : Page → List String
premisesOf home = premises
premisesOf _    = []

siteName siteUrl : String
siteName = "Riccardo Borsetto"
siteUrl  = "https://eapiova.github.io"

fullTitle : Page → String
fullTitle home = siteName
fullTitle p    = pageTitle p ++ " · " ++ siteName

-- Each page as the definition it comes from, for the Agda design.
signatureOf : Page → String
signatureOf home         = signature homeBody
signatureOf research     = signature researchBody
signatureOf publications = signature pub
signatureOf talks        = signature allTalks
signatureOf teaching     = signature teachingBody
signatureOf software     = signature projects
signatureOf cv           = signature cvBody
signatureOf contact      = signature contactBody

stylesheet : Design → Asset
stylesheet plain = plainStyle
stylesheet agda  = agdaStyle

-- In the Agda design the name is a module name, so it has no space.
siteNameIn : Design → String
siteNameIn plain = siteName
siteNameIn agda  = "RiccardoBorsetto"

switchLabel : Design → String
switchLabel plain = "View this page as an Agda module"
switchLabel agda  = "View this page in the plain design"

document : Design → Date → Page → String
document d today p = unlines (
    "<!doctype html>"
  ∷ "<html lang=\"en\">"
  ∷ "<head>"
  ∷ "  <meta charset=\"utf-8\">"
  ∷ "  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">"
  ∷ ("  <title>" ++ escape (fullTitle p) ++ "</title>")
  ∷ ("  <meta name=\"author\" content=\"" ++ siteName ++ "\">")
  ∷ ("  <meta name=\"description\" content=\"" ++ escape (description p) ++ "\">")
  ∷ ((if isHidden p then "  <meta name=\"robots\" content=\"noindex\">\n" else "") ++ ("  <link rel=\"canonical\" href=\"" ++ canonical ++ "\">"))
  ∷ ("  <meta property=\"og:url\" content=\"" ++ canonical ++ "\">")
  ∷ "  <meta property=\"og:type\" content=\"website\">"
  ∷ ("  <meta property=\"og:title\" content=\"" ++ escape (fullTitle p) ++ "\">")
  ∷ ("  <meta property=\"og:description\" content=\"" ++ escape (description p) ++ "\">")
  ∷ ("  <meta property=\"og:site_name\" content=\"" ++ siteName ++ "\">")
  ∷ ("  <link rel=\"preload\" href=\"" ++ root d ++ assetPath serifRegular ++ "\" as=\"font\" type=\"font/woff2\" crossorigin>")
  ∷ ("  <link rel=\"stylesheet\" href=\"" ++ root d ++ assetPath (stylesheet d) ++ "\">")
  ∷ "</head>"
  ∷ "<body>"
  ∷ "  <a class=\"skip-link\" href=\"#content\">Skip to main content</a>"
  ∷ "  <header class=\"site-header\">"
  ∷ siteNameLine d p L.++
    "    <nav aria-label=\"Primary navigation\">"
  ∷ "      <ul>"
  ∷ map navItem navigation L.++
    "      </ul>"
  ∷ "    </nav>"
  ∷ "  </header>"
  ∷ ""
  ∷ "  <main id=\"content\" tabindex=\"-1\">"
  ∷ pageHeader (premisesOf p) L.++
    signatureLine d L.++
    map ("    " ++_) (render (root d) (body today p)) L.++
    "  </main>"
  ∷ ""
  ∷ "  <footer class=\"site-footer\">"
  ∷ ("    <p>Generated by a total Agda program, which checks that every internal link resolves.</p>")
  ∷ ("    <p class=\"switch\"><a href=\"" ++ root d ++ outPath (other d) p ++ "\">" ++ switchLabel d ++ "</a></p>")
  ∷ "  </footer>"
  ∷ "</body>"
  ∷ "</html>"
  ∷ [])
  where
  -- Both designs name the plain page as the canonical one.
  canonical = siteUrl ++ "/" ++ path p
  -- The plain home page has the name as its title already.
  siteNameLine : Design → Page → List String
  siteNameLine plain home = []
  siteNameLine _     _    = ("    <a class=\"site-name\" href=\"" ++ path home ++ "\">" ++ siteNameIn d ++ "</a>") ∷ []
  signatureLine : Design → List String
  signatureLine plain = []
  signatureLine agda  = ("    <p class=\"signature\"><code>" ++ escape (signatureOf p) ++ "</code></p>") ∷ []
  pageHeader : List String → List String
  pageHeader [] =
      "    <header class=\"page-header\">"
    ∷ ("      <h1>" ++ escape (pageTitle p) ++ "</h1>")
    ∷ "    </header>" ∷ []
  pageHeader ps =
      "    <header class=\"page-header judgement\">"
    ∷ ("      <ul class=\"premises\">" ++ S.concat (map (λ x → "<li>" ++ escape x ++ "</li>") ps) ++ "</ul>")
    ∷ ("      <h1>" ++ escape (pageTitle p) ++ "</h1>")
    ∷ ("      <p class=\"rule-label\">" ++ escape ruleLabel ++ "</p>")
    ∷ "    </header>" ∷ []
  navItem : Page → String
  navItem q = "        <li><a href=\"" ++ path q ++ "\""
            ++ (if path q == path p then " aria-current=\"page\"" else "")
            ++ ">" ++ navLabel q ++ "</a></li>"
