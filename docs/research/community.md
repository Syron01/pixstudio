# PixStudio Community Research: ibis Paint X User Sentiment

**Date:** 2026-11-12
**Purpose:** UX research for PixStudio (Flutter drawing app) competing with ibis Paint X. Identify what to design against (complaints, wishes), what to keep (loved features, habits), and how to win switchers.
**Scope:** Reddit (r/Ibispaintx, r/DigitalArt, r/ArtistLounge, r/Android-adjacent, r/ClipStudio, r/InfinitePainter, r/ProCreate, r/learnart, r/krita, r/ArtistHate, r/Artadvice), Apple App Store reviews (US/NO/GB), Google Play review excerpts, official ibisPaint pages (ibispaint.com, @ibisPaint on X, ibisPaint on Facebook), YouTube video metadata/comment excerpts, X/Twitter posts, Facebook groups, TikTok/Instagram/Lemon8 excerpts, expert reviews.

## Methodology & access notes

- Reddit blocks direct scraping (HTTP 403 on reddit.com and old.reddit.com). Thread content was retrieved via the safereddit.com mirror where cached, plus search-engine snippets of thread/comment text. Some very recent (2026) threads were only reachable as snippets; those findings are marked *(snippet)*.
- YouTube watch pages are JS-rendered; comments could not be fetched directly. Video titles, descriptions, chapter lists, and top-comment excerpts were captured via search snippets.
- X/Twitter: user tweets captured via search snippets; official @ibisPaint tweet text verified via the fxtwitter API.
- Apple App Store review pages were fetched directly (US, Norway, GB locales). Google Play reviews are JS-rendered; only search-snippet excerpts were available.
- Quotes below are verbatim as captured by the retrieval tools; minor transcription/username variants may exist (e.g., u/lthuea vs u/lithuea in the same thread). Paraphrases are labeled.
- Pricing varies by region/platform and changes over time; figures are "as reported" by sources, not verified current prices.

---

## 1. Top 15 complaints (ranked by frequency/severity across sources)

### 1. Ads everywhere — even when exiting a painting
The single most repeated complaint. Ads interrupt core flow, not just menus.
- "hell I can't even exit a painting now without having to watch a 10 second ad" — u/lithuea, r/Ibispaintx "how is this app getting more and more miserable to use" (https://www.reddit.com/r/Ibispaintx/comments/1iclaqb/how_is_this_app_getting_more_and_more_miserable/)
- "tired and I don't want to have to spend 5 minutes watching ads just to exit a painting" — same thread
- "Money's being made off me from just USING the damn app thru ads!" — u/The_Barbiter1 (https://www.reddit.com/r/Ibispaintx/comments/xmfprf/wtf_%F0%9D%98%9E%F0%9D%98%A9%F0%9D%98%BA_moneys_being_made_off_me_from_just_using/)
- "I've recently been bombarded by ads... I don't believe in paying to create art and ibispaint X is one of the few free drawing [apps]" *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/1qgnwch/has_anyone_noticed_the_amount_of_ads_recently/)
- "constant ads every few moments... glitchy" — App Store review, Bella ❤️funneh and the krew, 03/16/24 (https://apps.apple.com/us/app/ibis-paint/id441179131?see-all=reviews)
- Ads even block speedpaint screen-recordings: "ads get in the way and block some of the painting" — u/GooseWide307 (https://www.reddit.com/r/Ibispaintx/comments/1gyyjl7/how_do_i_record_my_speedpaints_without_ads/)
- Workarounds users resort to: "I decided to stick with the old version and turned off ibis internet access" — u/KentuckyMayonaise (1iclaqb thread). Prime subscribers still report seeing ads (https://www.reddit.com/r/Ibispaintx/comments/1be84gj/i_have_prime_whats_up_with_the_ad_is_this_a_new/).

### 2. Ad-for-brushes unlock timer cut from ~16–18 hours to ~4 hours
The "watch one ad, unlock all brushes" ritual used to last most of a day; now it expires mid-session.
- "time for unlocked brushes after watching an ad has been decreased from 18 hours to only 4 hours" — u/lithuea (1iclaqb thread)
- "I thought it was originally 16 hours after watching an ad. Did they change this? :(" *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/1gnsmin/they_changed_the_hours/)
- "you just have to watch another ad when the 4 hours are up" — u/Top_Version_6050 (https://www.reddit.com/r/Ibispaintx/comments/1h5otlu/please_stop/)
- "large increase in ads for little to no increase in quality" — u/RoseStar707 (same thread)
- Community fatigue is so high there are meta-threads begging people to stop posting about it: "PLEASE STOP... unnecessary amount of posts about it!" — u/Curtainsfly (1h5otlu)
- Known workaround: never close the app — "it says for 4 hrs but if you never get off [the app it stays unlocked]" *(Instagram comment snippet)* (https://www.instagram.com/reel/DZIntqdlJIe/)

### 3. Paywall creep — features that were free (or basic) moved behind Premium
- "if you want users to pay for premium, make it have more features, not remove features for the normal experience" — u/lithuea (1iclaqb thread)
- "stuff that didn't used to be behind a paywall" — u/aleak16 (https://www.reddit.com/r/Ibispaintx/comments/1w5km6s/i_feel_like_some_ibis_paint_users_are_ungrateful/)
- "it feels kinda unnecessary to have such a feature behind a paywall" *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/1wfkhwh/is_this_new_and_why_does_it_have_to_be_premium/)
- "tone curve are behind a monthly subscription... Disappointed in that not being clear" — App Store review, Foxgahahyw, 12/10/2021 (https://apps.apple.com/no/app/441179131?see-all=reviews&platform=iphone)
- "new animation features should not have to be premium... also there shouldn't be such a big focus on advertising the Premium membership" — App Store review, Fahmeda21, 17/09/2023 (https://apps.apple.com/gb/app/ibis-paint/id441179131?see-all=reviews)
- Vector layers at launch were premium-gated: "the vector layer is supposed to help prevent the lineart from getting all blurry when changing the size of it, well ibis paint [paywalled it]" *(snippet)* — "One of the biggest middle fingers ibis paint has done" (https://www.reddit.com/r/Ibispaintx/comments/1bis7a0/one_of_the_biggest_middle_fingers_ibis_paint_has/)
- Official premium list confirms gates on: Animation Audio, 3D Materials, Smart Shape, Relief HQ filter (credits), Oil Paint filter, Trim expansion, Trash recovery, solo layer mode, transform undo/redo (https://ibispaint.com/newFeature.jsp?lang=en). "This is probably the dumbest thing I've seen behind a paywall" *(snippet)*: "Ibis Paint has a lot of catching up to do when compared to the other top art apps, Procreate and Clip studio" (https://www.reddit.com/r/Ibispaintx/comments/1wb4r16/this_is_probably_the_dumbest_thing_ive_seen/)
- Even premium has limits: "I have bought one month premium but I can't import unlimited original brushes??" (https://www.facebook.com/groups/ibispaintxartist/posts/1804114600759626/)

### 4. Subscription fatigue — users want a one-time purchase
- "I wish ibis paint x premium was a one time purchase" *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/1bah5i9/lasso_fill_too_laggy/)
- "I wish we can buy prime permanently" *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/16i73uy/new_animation_feature_only_allows_640x480_for/)
- "If PC have one time purchase then It's actually the mobile users are getting milked on. mobile is premium locked forever on a subscription" *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/1wwrt2s/does_anyone_think_i_pretty_sure_everyone_does_it/)
- "is it possible to do the one-time purchase on a tablet because the only option I'm seeing is the monthly or yearly charges?" *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/16iet66/question/)
- "I hate having to pay for a subscription" — u/SAMPLE_729 (https://www.reddit.com/r/DigitalArt/comments/1qrznev/what_drawing_app_do_you_use_and_why/)
- "pay 27 bucks per month... kinda a rip off" — App Store review, uno fan, 06/25/25 (US reviews page; note: likely conflating the ~$27.99/yr plan)
- Reported pricing: free with ads; ~$15.99 one-time "Remove Ads"; Premium ~$4.49/mo or ~$27.99/yr; "Smart" features consume credits (https://bilt.me/apps/ibis-paint-x). Procreate's one-time fee is repeatedly cited as the contrast (1qdbley, 1v1s6n5 threads).

### 5. PC version: free usage limited to 1 hour per day
- "why can we only have one hour for free on pc instead of dealing with ads like on mobile... on mobile i purchased [premium]" *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/1hd6uuy/ibis_paint_on_pc_limits_you_to_one_hour_per_day/)
- Cross-platform inequality is a recurring resentment (see also 1wwrt2s above).

### 6. Performance: lag on large canvases, many layers, and specific tools
- "it keeps lagging because the canvas is too large" (competition-mandated size) — u/Blank_kat666 reply context (https://www.reddit.com/r/Ibispaintx/comments/hhcd1o/lag_problems/)
- Lag "mostly happens while using bigger canvases of more than 3000x3000 and 2000x2000" — Wattpad tips/rants page *(snippet)* (https://www.wattpad.com/1110489502-we-on-%E2%94%80-tips-and-rants-%EF%BD%9C-when-ibis-paint-x-lags)
- "I've been using IbisPaint x for years with no issues but now the app is randomly going slow. I have plenty of storage and my iPad is up to [date]" *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/1l9bigq/why_is_my_ibispaint_x_randomly_degrading_framerate/)
- "Lasso fill too laggy" (thread title; 1bah5i9)
- Older phones lag above ~10 layers; layer ceiling depends on device RAM (https://www.reddit.com/r/Ibispaintx/comments/1aispi0/whats_the_max_amount_of_layers_you_guys_have_ever/)
- Entire YouTube tutorials exist for "How To Stop Brush Lag" (https://www.youtube.com/watch?v=u103kJEU2YI) and TikTok fixes "How to Fix IbisPaint X Lag When Canvas Is Too Big" (https://www.tiktok.com/@skarelle_/video/7670150678743895318) — evidence the problem is widespread enough to be a content genre.

### 7. Crashes, corruption, and lost work — with weak recovery
- "It keeps crashing and saying 'Error occurred taking you back to library' and exits me out of my canvas into my library" — Google Play review *(snippet)* (https://play.google.com/store/apps/details?id=jp.ne.ibis.ibispaintx.app)
- "There is no fix for this. If your file gets corrupted and cannot be restored, it's just lost. Sorry." — reply (https://www.reddit.com/r/Ibispaintx/comments/youjqq/my_art_file_crashed_and_it_wont_restore/)
- "deleted all my drawings... devastating" — u/aikeruni; "doesn't have a cloud system... unless exported" — u/frozendaffodil (https://www.reddit.com/r/Ibispaintx/comments/kjt1t1/i_lost_all_my_ibis_paint_x_data_when_reinstalling/)
- "IBISXPAINT gallery wipe??" *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/1x61rzo/ibisxpaint_gallery_wipe/)
- "ibispaint keeps auto undoing for no reason without my input... I have to be constantly hitting redo" *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/1lidyts/ibispaint_keeps_auto_undoing_for_no_reason/)
- Official confirmation of a layer-loss bug: "ver. 12.0.3 has been released. We have fixed a bug that could cause the contents of a layer to disappear" — @ibisPaint, Apr 3 2024 (https://x.com/ibisPaint/status/1775374692389654857)
- "very buggy. It has a habit of crashing with no warning... playback/movie feature crashes" — App Store, Snorg3, 24/08/2020; "Mine is in Japanese... I also lost my drawings, so bad review from me😞" — t1tnamor, 21/05/2020 (GB/NO review pages)
- "IBIS paint broke me..." — YouTube video title, 883 comments (https://www.youtube.com/watch?v=NL8GtnGdHeU); "Ibis Paint Keeps Crashing on Tablet? My Frustrating..." — Lemon8 post (https://www.lemon8-app.com/@creepypasta_artist3/7463502991056929322)

### 8. Cloud storage free tier is tiny; backups are manual and painful
- "Cloud storage is absolute shit unless you are subscribed. You can only save 5 drawings at most :(" — u/LemonBoiYT (kjt1t1 thread)
- Official: free cloud = 64MB; Premium = 20GB; canceling Premium shrinks space to 64MB and unused files are deleted after 180 days (https://ibispaint.com/aboutCloud.jsp?lang=en)
- "I don't have the money for a monthly/yearly membership... you can back them up individually on dropbox but I have somewhere between two to three hundred drawings and it would be really time consuming" — u/ltJustMe (https://www.reddit.com/r/Ibispaintx/comments/17cfahi/is_there_a_way_to_back_up_all_my_art_files_and/)
- Tablet broke → all art lost (https://www.reddit.com/r/IbispaintX/comments/13jtmr6/how_can_i_save_an_art_on_my_device_but_not_on/); transferring to a new phone via cloud sync is a recurring question (https://www.reddit.com/r/Ibispaintx/comments/1r5s6wl/downloading_cloud_synced_works/)

### 9. Stabilizer quality: wobbly lines even at max; "trash" vs competitors
- "Ibis has weak Stabilizer settings, while Procreate has manageable ones" — u/CommentFolk (https://www.reddit.com/r/ArtistLounge/comments/1ns3jsq/procreate_vs_ibispaint/)
- "I like ibispaint a lot, but the stabilizer is trash for me. I usually use sketchbook steady stroke option, it's perfect" *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/1avk8nt/how_can_i_do_less_tremble_traits/)
- "doesn't do shit for me, even on 10" — stabilizer thread (https://www.reddit.com/r/Ibispaintx/comments/1e2r3mi/do_you_draw_with_stabilizer_on/)
- "maxed stabilizer but still wobbly lines?" — finger-on-phone user; advice is Force Fade + rulers + shorter strokes, i.e., workarounds instead of fixes (https://www.reddit.com/r/Ibispaintx/comments/181ti30/maxed_stabilizer_but_still_wobbly_lines/)

### 10. v14.1.0 brush-feel change (stroke prediction) backlash — users pin old versions
- "Why tf are the brushes now acting like this in 14.1.0???" — "When youre someone whos been using ibis paint for years and (I started digitally drawing [with ibis]..." *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/1wak3du/why_tf_are_the_brushes_now_acting_like_this_in/)
- Viral workaround comment: "settings > for professionals > brush stroke prediction > OFF stabiliser > legacy stabiliser > ON youre welcome" (1wak3du and https://www.reddit.com/r/Ibispaintx/comments/1wb89r1/how_to_make_the_brushes_move_the_same_as_before/)
- ibis officially acknowledged the backlash: "I'm not used to the new brush feel in ibisPaint... You can always switch back to the previous brush feel by turning off 'Brush Stroke Prediction'... enabling 'Use Legacy [Stabilization]'" (https://www.facebook.com/ibisPaint/posts/im-not-used-to-the-new-brush-feel-in-ibispaint-you-can-always-switch-back-to-the/1558961899598316/)
- "I'm currently using an older version, and I've seen people who updated were pretty disappointed by changes like the stabiliser" *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/1xeze2b/is_it_worth_it_to_update_ibis/)
- Lesson: brush feel is muscle memory; changing it silently is a trust-killer.

### 11. UI clutter, new-UI regressions, and buried settings
- "New ui is genuinely crap... Importing new images into a blank custom image is hard now. With how close the buttons are I almost always click the X despite trying to [tap import]" *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/1sbthqp/new_ui_is_genuinely_crap/)
- "Is there any way to make the UI bigger?? I don't remember [it being this small]... i've looked at the settings and couldn't find anything" *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/1sh4bos/is_there_any_way_to_make_the_ui_bigger_i_dont/)
- "Still learning - what do these buttons mean?... I can't figure out how to pull up the tutorial again" *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/1s4myc5/still_learning_what_do_these_buttons_mean/)
- ibis criticized for "cluttered interfaces on tablets" vs Procreate's "sleek UI, shortcuts" (https://www.reddit.com/r/Ibispaintx/comments/1qdbley/why_procreate_is_favoured_usually_by_majority/); expert review lists "busy UI" as a con (https://bilt.me/apps/ibis-paint-x)
- Settings are so buried that fixes live under "for professionals": floating layer window bug fixed via "settings > for professionals > set new layer as current layer > OFF" *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/1wb5orl/issue_with_floating_layer_window_after_latest/); buttons move between updates ("I swear this used to be different", https://www.reddit.com/r/Ibispaintx/comments/1coxbw6/i_swear_this_used_to_be_different/; line tool dots changed, https://www.reddit.com/r/Ibispaintx/comments/1l05vdy/what_did_they_do_with_the_line_tool_things/)
- Counterpoint: some users call ibis "simple and neat" (App Store, Sagewings) and "clean interface" (u/SirN3m3th, 1qrznev) — clutter perception is device- and workflow-dependent.

### 12. Text tool weakness + PSD export rasterizes text
- "Whenever I send a manga panel (I typeset) as PSD to someone apparently they cannot edit it because all the text layers are 'Rasterized'" — u/One_Confection3347 context (https://www.reddit.com/r/Ibispaintx/comments/iwtzpl/i_have_a_problem_with_exporting_files_as_psd/); workaround is exporting IPV instead of PSD
- Text tool option sometimes missing entirely: "Help! Ibis paint not even giving me the option to add text" (https://www.reddit.com/r/Ibispaintx/comments/1bw7z9p/help_ibis_paint_not_even_giving_me_the_option_to/)
- Font import is a multi-step QR/file ritual (https://ibispaint.com/lecture/index.jsp?no=37&lang=en; TikTok/Instagram font tutorials)

### 13. PSD export/import failures; no CMYK/vector export for print
- "When I try to convert it to psd file it keeps saying it can't load the file" — u/Sure_Pomelo9258; error detail: "failed to share an artwork detail: can't get information of the file system. failed to get the path of the cache directory" — u/Delicious_Macaron726; fixes involve cache-folder digging and enabling every permission (https://www.reddit.com/r/Ibispaintx/comments/vfoh7d/i_cant_export_psd_files_in_ibispaint/)
- "I'm trying to move my drawing in CSP to ibis and I had a psd file saved but everytime I try to open it in ibis, it's just 1 layer instead of [many]" *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/1lc46bh/psd_file_not_having_layers_in_ibis_paint/)
- "it's required to be made on a vector layer and be in CMYK. However it's not letting me export [that way]" *(snippet)* — school yearbook decals (https://www.reddit.com/r/Ibispaintx/comments/1th7e0i/how_to_export_this_way/); teachers require PSD/layered files (https://www.reddit.com/r/Ibispaintx/comments/1sv3bav/save_as_layered_file/)

### 14. Animation: free resolution cap, audio forces 60fps, export paywalls
- "New animation feature only allows 640x480 for free users" (thread title, 2023) (https://www.reddit.com/r/Ibispaintx/comments/16i73uy/new_animation_feature_only_allows_640x480_for/)
- "adding audio permanently forces your animation to be 60fps, meaning those who are more used to lesser frame rates like 12fps animators cannot [use it]" — Facebook review of the animation/audio update *(snippet)* (https://www.facebook.com/aki.art.669045/posts/yeah-ibis-paint-animation-and-audio-update-is-quite-ass-and-heres-my-thoughts-so/1068525729106081/)
- "unable to animate while the music is added" — u/listeningtoewe (https://www.reddit.com/r/Ibispaintx/comments/1wayiov/new_audio_update_sucks/)
- "Why IbisPaint Premium Makes Animations 60 FPS" — TikTok explainer (https://www.tiktok.com/@stinkmaster10/video/7682901259514416415); premium paywall accidentally applied to a cover sticker, then rolled back (https://www.tiktok.com/@mattdartz/video/7680487328758123794)
- Animation audio tracks are premium-only per official feature list (https://ibispaint.com/newFeature.jsp?lang=en)

### 15. Drawing-feel & input issues: blending/smudge, stylus offset, palm rejection, accidental undo
- "Blending sucks, but everything else is nice because all the brushes are free" — u/Murdxrmeadows (https://www.reddit.com/r/DigitalArt/comments/13jjtrq/how_good_is_ibispaint_0/)
- "the update for the smudge tool, I don't really like" — App Store, -Cosmic-Dragon-, 12/07/2021 (GB reviews)
- "if you get a stylus that isn't an apple or wad com... lines you draw don't quite match up" — App Store, Jenj79, 27/06/2020 (GB reviews) — third-party stylus parallax/offset on Android
- Palm rejection setting greyed out / hidden: "How do I turn on palm rejection, I am using a tablet (Samsung s7 tablet) and it's greyed out" (https://www.reddit.com/r/Ibispaintx/comments/jxreoy/palm_rejection/); it hides behind the "button 1" setting (https://www.reddit.com/r/Ibispaintx/comments/pzbmkt/palm_rejection_setting_not_there/)
- Accidental two-finger undo deletes strokes: "Strokes keep disappearing after second finger touches the screen" — advice: "2 fingers is undo. Use a drawing glove to avoid accidental 2 finger touch" (https://www.reddit.com/r/Ibispaintx/comments/19f9gpe/strokes_keep_disappearing_after_second_finger/); redo gesture fails on some tablets (https://www.reddit.com/r/Ibispaintx/comments/1k88wg4/redo_shortcut_3_finger_tap_not_working/)
- 3D pose feature called "utterly useless" because poses can't be adjusted/moved *(snippet)* (https://www.reddit.com/r/Ibispaintx/comments/1w9w39n/this_feature_is_utterly_useless/)

**Honorable mentions:** speedpaint export quality/zoom issues (https://www.reddit.com/r/Ibispaintx/comments/1izlfo5/how_do_i_get_this_type_of_speedpaint_again_bad/, https://www.reddit.com/r/Ibispaintx/comments/1tg1ydf/how_do_i_save_speedpaint_properly_post_explains/); speedpaints don't show grid usage (https://www.reddit.com/r/Ibispaintx/comments/1rxw7q9/before_anything_please_do_not_send_hate_to_any/); art looks low-quality after saving/posting to socials (https://www.reddit.com/r/ArtistLounge/comments/1j6txyd/does_anyone_know_how_to_make_art_high_qualityhd/); "It lacks functionality" — u/grimmistired (13jjtrq); fear the free app won't stay free: "Im worried my free drawing app is going to stop being free" — u/YellowFucktwit (1iclaqb).

---

## 2. Top 15 most-requested features / wishes

1. **One-time / lifetime purchase instead of subscription** (or a permanently generous free tier). "I wish ibis paint x premium was a one time purchase" (1bah5i9); "I wish we can buy prime permanently" (16i73uy); Procreate's one-time fee is the benchmark (1qdbley, 1v1s6n5).
2. **No ads on core actions** — exiting/saving a painting, recording speedpaints; fewer ads overall (1iclaqb, 1gyyjl7, xmfprf).
3. **Restore long brush-unlock windows (16–18h) or make all brushes free** (1gnsmin, 1h5otlu, 1qgnwch). "more brushes, not having to buy premium... no ads" — App Store, Pikexxyy (NO reviews).
4. **Free, unlimited cloud backup + cross-device sync** (kjt1t1, 17cfahi, 1r5s6wl, 13jtmr6). Users with 200–300 drawings can't afford premium and can't back up one-by-one.
5. **A genuinely good stabilizer** — Sketchbook "steady stroke" / Procreate-level smoothing, while keeping the legacy feel as an option (1avk8nt, 1ns3jsq, 1e2r3mi, 1wak3du).
6. **Higher-resolution animation for free** (above 640×480) and free animation export (16i73uy; Fahmeda21 App Store).
7. **Animation audio that doesn't force 60fps** — support 12fps-style animators, allow frame editing with audio attached (FB aki.art review; 1wayiov).
8. **PSD export with editable text layers** (iwtzpl) — critical for manga/typesetting handoff to Photoshop.
9. **Reliable layered PSD import/export** (vfoh7d, 1lc46bh) and **CMYK/vector export for print/school** (1th7e0i, 1sv3bav).
10. **Folders & favorites**: gallery folders (18o5snp: "amazed this has not been implemented yet when majority of art apps have project folders" — u/cosmos10040; ibis later added Artworks Folder in v12.2.0, https://www.youtube.com/shorts/tzStCBfON9U) and brush folders/starring (1ex9tsa: "Folders that are collapsible would be so perfect, you could quickly rummage through your grass brushes, hair brushes, etc.").
11. **UI scaling + cleaner layout + less premium upselling** (1sh4bos, 1sbthqp, Fahmeda21 App Store, 1qdbley).
12. **Poseable 3D mannequins / pose materials for beginners, free** — "I think there should be an option in the materials for poses... easier for beginners" — App Store, Tomoko_Star (GB); make existing 3D poses adjustable/movable (1w9w39n).
13. **Brush interoperability**: import .abr/.sut from Photoshop/CSP, unlimited custom brush import even on free tier (FB 1804114600759626; https://www.reddit.com/r/ClipStudio/comments/oteqyo/is_there_a_way_to_import_brushes_from_ibis_paint/ — ibis brushes can't leave the ecosystem today).
14. **Better speedpaint/timelapse export**: no ad interruptions, no watermark, follows zoom, high quality (1gyyjl7, 1tg1ydf, 1izlfo5, 1rxw7q9).
15. **Free "smart"/protection tools**: AI Disturbance anti-AI filter free in-app (https://www.reddit.com/r/ArtistHate/comments/1m9r5yw/honestly_this_feature_shouldnt_be_premium/ — "I wish there was an in-app way to do that for free"), plus Smart Shape, trash recovery, and transform undo/redo ungated (official premium list, ibispaint.com/newFeature.jsp; Smart Shape praise: https://www.reddit.com/r/Ibispaintx/comments/1wcmo84/i_havent_seen_nobody_talk_about_this_feature_yet/).

**Also requested:** sort imported reference folders by date (https://www.reddit.com/r/Ibispaintx/comments/1x6xdw6/does_anyone_know_how_to_sort_a_folder_when_you/); version history / "save artwork at this point" recovery (https://www.reddit.com/r/Ibispaintx/comments/1dtuazw/how_do_i_undo_this/, https://www.reddit.com/r/Ibispaintx/comments/14zttch/can_i_get_back_a_version_of_my_drawing_prior_to/); PC/mobile feature parity (1hd6uuy, 1wwrt2s).

---

## 3. What users LOVE about ibis (keep these in PixStudio)

1. **Massive brush library that is effectively free.** 15,000+ brushes (https://www.creativebloq.com/buying-guides/best-drawing-app-for-android); "all the brushes are free" (u/Murdxrmeadows, 13jjtrq); "you can access more brushes without having to buy passes+ adverts... it has my absolute favourite drawing app" — App Store, 24oc (GB). Named favorites in daily use: Airbrush, Watercolor, Pen fade, Felt tip pen hard, Love pen (u/Melloeury, https://www.reddit.com/r/Ibispaintx/comments/17dvoaz/what_brushes_do_you_guys_use_to_color_and_shade/).
2. **The "watch one ad, unlock everything" generosity model** (vs hard paywalls): "Ibis paint is VERY generous" — u/Weekly_Flounder_1880 (1w5km6s); "It just has a lot of features and you can unlock it by just watching one ad" (https://www.belltreeforums.com/threads/need-help-with-finding-a-good-stylus-for-tablet.558729/). Users defend ibis fiercely when attacked.
3. **QR-code brush sharing ecosystem.** Brush codes circulate on TikTok/Pinterest/Instagram; import via brushes > three dots > import brush QR (https://www.reddit.com/r/Ibispaintx/comments/mrw406/i_finally_found_out_how_to_import_brushes_with_qr/; https://www.instagram.com/reel/DbBA4amj7-4/). This is a social distribution channel, not just a feature.
4. **Built-in timelapse/speedpaint recording + time tracking.** Krita users ask for "a recording or timelapse feature like in Ibis Paint" (https://www.reddit.com/r/krita/comments/1brv4r0/is_there_a_recording_or_timelapse_feature_like_in/); "the time lapse feature [encourages creativity]" — TinaBrush, Lemon8 (https://www.lemon8-app.com/@occultclassy/7490936967681655338); time tracking is a point of pride: "My current piece has already taken 533:16 hours" (https://www.reddit.com/r/ArtistLounge/comments/1fzyava/is_it_normal_to_spend_this_much_time_into_your/). Speedpaints double as anti-AI proof (https://www.reddit.com/r/Ibispaintx/comments/1tkg0om/speedpaint_for_people_who_think_im_using_ai/).
5. **Gesture shortcuts as muscle memory.** Two-finger tap undo, three-finger tap redo, pinch zoom, circle-drag rotate, two-finger drag pan (official: https://ibispaint.com/lecture/index.jsp?no=151&lang=en). In Infinite Painter, broken two-finger undo is "a huge deal breaker for me" (https://www.reddit.com/r/InfinitePainter/comments/12cvhh8/two_finger_undo_not_working/). Gestures are a switching cost — match them.
6. **Finger-friendly on cheap Android phones.** "Ibispaint is targeted towards artists who don't use a stylus... Procreate... will not feel good to use without a stylus" — u/Puspaint (https://www.reddit.com/r/ArtistLounge/comments/140gbk7/procreate_or_ibis_paint_x_free_version/). Many users draw with a finger and improve with practice: "I was bad at the beginning but I got used to it" (https://www.reddit.com/r/Ibispaintx/comments/iuq2o3/finger_or_stylus/).
7. **Filters, effects, and unique tools.** Waterdrop and bevel effects are fan favorites (https://www.facebook.com/groups/ibispaintxmemes/posts/792163509505918/); floating Reference Window ("a floating mini screen to see another image or your entire drawing as a whole", https://www.reddit.com/r/Ibispaintx/comments/10fci7d/what_is_the_reference_window_how_do_i_use_it/); "ibis offers a lot of amazing stuff that can be seen nowhere else" (1qdbley); Procreate lacks bucket tool settings (u/zeepeppo, 1ns3jsq) and image-extraction-style conveniences (140gbk7).
8. **Speed/convenience of common operations.** "Every procreate tutorial is just 500 steps to do something thatd take 2 clicks on ibis paint im tired shoot me dead" — @mistigri_0000, Oct 3 (1.7K likes) (https://x.com/mistigri_0000). ibis is perceived as the faster tool for everyday tasks.
9. **Community, tutorials, and help culture.** Official lecture series (ibispaint.com/lecture), r/Ibispaintx as a help desk, brush-code sharing, "This app has started me off in digital art 5 years ago and now it's still surprising me every day" (https://www.facebook.com/groups/ibispaintxartist/posts/1616006109570477/).
10. **Comfort and familiarity.** "I keep coming back to ibis" — App Store, SianyWolf (GB); users stay "due to comfort" (u/Pxnda_Cakes, 1qrznev); "Ibis is super convenient... without the price tag" — u/jadeeyedcalico (13jjtrq). Even switchers admit ibis is "just fine" for professional illustration (https://www.reddit.com/r/ClipStudio/comments/1v2jbwr/is_switching_from_ibis_paint_x_to_clip_studio/).

---

## 4. Typical workflows

**Phone-only artists (the core ibis demographic).**
- Young/broke artists on Android phones: "kinda broke and only draw on my phone hahahah" — u/Moonie_ming (1qrznev). Beginners ask "Can I use just my finger on my phone to draw?" (https://www.reddit.com/r/Ibispaintx/comments/1wtru16/can_i_use_just_my_finger_on_my_phone_to_draw/) and "How do you phone artists do it... This is legitimately bringing me physical pain. Its been half an hour and I cant even sketch a basic structure" (https://www.reddit.com/r/Ibispaintx/comments/1qwqxog/how_do_you_phone_artists_do_it/). Some feel equipment-gated: "considering quitting art because i don't have the equipment" (https://www.reddit.com/r/Ibispaintx/comments/1qa41yh/is_it_possible_to_create_something_like_this_with/).

**Finger vs stylus.**
- Large finger-drawing cohort; cheap capacitive "touch pens" common; pressure sensitivity often absent or unreliable on Android (iuq2o3; Jenj79 App Store: non-Apple/Wacom stylus lines "don't quite match up"). Drawing gloves used to prevent accidental two-finger undo (19f9gpe). Finger users lean harder on stabilizer and Force Fade (181ti30).

**Stabilizer usage.**
- Common settings: 5 ("I keep it at a five") or 10 ("On all the time at 10"); some keep it off for sketchy styles ("my artstyle demands shaky hands"); beginners debate dependency (https://www.reddit.com/r/Ibispaintx/comments/1n8tm7z/would_you_recommend_stabilizer_for_beginner/). Post-14.1.0, many disable Brush Stroke Prediction and enable Legacy Stabilizer (1wak3du).

**Layer counts.**
- Reported range 3–500; "Are 101 layers normal" (https://www.reddit.com/r/Ibispaintx/comments/1ogiest/are_101_layers_normal/); "I've got an s22 ultra and somehow my phone can handle it" (347 layers, 1aispi0). Layer ceiling scales with canvas size and device RAM; older phones lag above ~10 layers. Layer-heavy workflows (lineart + flat + shade + effects per element) are normal, not edge cases.

**Canvas sizes.**
- Finished pieces at 2000×2000 to 3000×3000+; lag threshold reported around those sizes (Wattpad rant; hhcd1o). Users export "HD" for social posting and complain about quality loss after saving/uploading (1j6txyd). Competition/school mandates sometimes force specific large sizes (hhcd1o) or CMYK/vector (1th7e0i).

**Animation usage.**
- Frame-by-frame animation for TikTok and ArtFight attacks (https://www.reddit.com/r/ArtfightProfiles/comments/1udaozt/im_hoping_to_do_a_couple_of_animated_attacks_this/). 12fps-style animators exist and are hurt by the 60fps audio forcing (FB aki.art). Free users capped at 640×480 (16i73uy). Animation is a growth surface, not a niche.

**Speedpaint/social loop.**
- Draw → record timelapse → post to TikTok/Instagram as process proof and anti-AI evidence (1tkg0om; TikTok speedpaint genre). Ads interrupting recordings are a real pain (1gyyjl7). Time-spent stats are shared proudly (1fzyava).

**References & multi-device.**
- Tablet for drawing + phone for references; phone-only when traveling (https://www.reddit.com/r/Ibispaintx/comments/x50po3/weird_question_but_where_do_you_keep_your/); floating Reference Window used in-app (10fci7d).

**Backup & handoff.**
- Manual IPV exports to Dropbox/Files (17cfahi, 1jx71es); cloud sync for device changes (1r5s6wl); PSD handoff to Photoshop/CSP for manga typesetting and school (iwtzpl, 1sv3bav). Recovery via timelapse "Save Artwork at This Point" is a known trick (1dtuazw).

---

## 5. Switching triggers

### Why users leave for Procreate
- Buying an iPad is the #1 gateway; peers push it: "A lot of people have told me to get procreate instead of continuing to [use ibis]" (https://www.reddit.com/r/Artadvice/comments/1it9ipa/a_lot_of_people_have_told_me_to_get_procreate/).
- One-time price, no ads, sleek UI + shortcuts, better stabilizer, Apple Pencil pressure (1qdbley: "Procreate has shortcuts / Sleek brushes and textures / Premium interface"; miifanatic_1788: "no ads"; 1ns3jsq: stabilizer comparison).
- Exhaustion with ibis limits: "I've only ever used ibis paint but I'm honestly SO sick of the limitations it [has]" *(snippet)* (https://www.reddit.com/r/ProCreate/comments/1obowvs/is_procreate_worth_the_buy/); fresh switchers exist as of Nov 2026 (https://www.reddit.com/r/Artadvice/comments/1wrqvrb/is_it_worth_it_to_switch_from_ibis_paint_x_to/).
- Counter-pull: Procreate is stylus-dependent (Puspaint, 140gbk7), minimal-to-a-fault settings ("sometimes it can be a pain in the ass trying to find some setting" — u/Dr4fl, 1apn1yx), lacks bucket settings and ibis conveniences, and its tutorials feel like "500 steps" (mistigri tweet).

### Why users leave for Clip Studio Paint
- Professional/commission ambitions: "CSP is more 'professional'" (1v2jbwr); 3D models and asset-store brushes: "using CSP is fun! You can get a lot of awesome brushes and 3D models if you're struggling with drawing something specific" (https://www.reddit.com/r/ClipStudio/comments/1gns029/switching_from_ibispaint_to_this_app_some_art_i/).
- Comic/animation tooling; UI is familiar enough ("it's ui is similar to ibis paint", https://www.reddit.com/r/ClipStudio/comments/1o5dn9m/switching_programs_from_ibis_paint_x_to_clip/).
- Counter-pull: subscription fatigue follows them to CSP; "for illustration, even in a professional level, Ibis is just fine" (1v2jbwr).

### Why users leave for Infinite Painter
- Brush engine feel and one-time purchase on Android: "Infinite painter is my go to" (u/knightsjoker, 1aoxanp); "Ibis... most expensive... don't see why better than Infinite Painter" (u/IamNarf, 1aoxanp); YouTube comment "Infinite painter getting the glaze it deserves" (https://www.youtube.com/watch?v=Ge27CTIj-L0).
- Counter-pull: ibis brush feel is hard to replicate: "I want to switch from Ibis Paint to Infinite Painter permanently but I haven't been able to find a brush that looks like my main one on Ibis" — u/JuicyGravitas (https://www.reddit.com/r/InfinitePainter/comments/1ta1l66/are_there_any_brushes_that_can_emulate_this_ibis/); pen-pressure differences change feel (u/Icy_Comfortable9926).

### What keeps users on ibis (switching costs)
- Favorite brushes that don't exist elsewhere (1ta1l66); gesture muscle memory (12cvhh8 "huge deal breaker"); the free/ad-unlocked library; comfort and years of habit (Pxnda_Cakes; SianyWolf); belief that ibis is "just fine" even professionally (1v2jbwr).

### What would make them try a new free app (synthesis)
- Truly free core drawing (all basic brushes/tools) without ad gates on exit/save/record; ads, if any, never interrupt flow.
- One-time purchase option for extras; no subscription-only basics; no PC/mobile inequality.
- Brush compatibility: import existing brush codes/.abr, and replicate the ibis "main brush" feel; respect legacy brush feel (never silently change stroke behavior).
- Free cloud backup/sync so 200–300 drawings are safe; crash-proof autosave + version history.
- Familiar gestures (2-finger undo / 3-finger redo) on day one.
- Smooth performance on cheap Android phones at 2000–3000px canvases with 50–100+ layers; a stabilizer that actually smooths finger strokes.
- Free timelapse export (no watermark/ads) for the TikTok loop; free animation at usable resolution.
- Clean, scalable UI with discoverable settings; folders for gallery and brushes.

---

## 6. Design implications for PixStudio (quick reference)

| ibis weakness | PixStudio stance |
|---|---|
| Ads on exit/save/record | Never interrupt flow; monetize via optional one-time unlock, not ad gates |
| 4h brush timer | All core brushes free permanently; premium = extras, not basics |
| Paywall creep (tone curve, transform undo, trash recovery) | Basic pro tools (curves, transform undo, trash recovery) free |
| Subscription-only | One-time purchase tier; transparent pricing |
| 64MB cloud / 5 artworks | Free local-first autosave + version history; generous free sync |
| Lag >2000px / many layers | Flutter rendering budget: 3000×3000, 100+ layers, 60fps stroke on mid-range Android |
| Weak stabilizer | High-quality predictive stabilization + legacy mode toggle; finger-optimized |
| 14.1.0 brush-feel backlash | Never change stroke behavior silently; versioned brush engine |
| PSD text rasterized / export errors | Faithful PSD import/export incl. editable text; CMYK option |
| Animation 640×480 / 60fps audio forcing | Free animation at canvas resolution; arbitrary fps; audio without frame-rate forcing |
| UI clutter / buried settings | Scalable UI, simple defaults, "pro" settings optional |
| Lost work / corruption | Crash-safe autosave, gallery wipe protection, free trash recovery |

**Keep from ibis:** huge free brush library + QR-style brush sharing, timelapse + time tracking, 2/3-finger gestures, finger-friendly cheap-phone performance, filters/effects + reference window, community/tutorial culture, 2-click convenience.

---

## 7. Source list

### Reddit (canonical URLs; content via safereddit.com mirror and/or search snippets)
- https://www.reddit.com/r/Ibispaintx/comments/1iclaqb/how_is_this_app_getting_more_and_more_miserable/
- https://www.reddit.com/r/Ibispaintx/comments/1qgnwch/has_anyone_noticed_the_amount_of_ads_recently/
- https://www.reddit.com/r/Ibispaintx/comments/1h5otlu/please_stop/
- https://www.reddit.com/r/Ibispaintx/comments/1gnsmin/they_changed_the_hours/
- https://www.reddit.com/r/Ibispaintx/comments/1w3nt8e/i_wish_theyd_change_this_already/
- https://www.reddit.com/r/Ibispaintx/comments/1w5km6s/i_feel_like_some_ibis_paint_users_are_ungrateful/
- https://www.reddit.com/r/Ibispaintx/comments/1v1s6n5/is_the_premium_subscription_for_ibispaint_worth/
- https://www.reddit.com/r/Ibispaintx/comments/1wb4r16/this_is_probably_the_dumbest_thing_ive_seen/
- https://www.reddit.com/r/Ibispaintx/comments/1wfkhwh/is_this_new_and_why_does_it_have_to_be_premium/
- https://www.reddit.com/r/Ibispaintx/comments/1hd6uuy/ibis_paint_on_pc_limits_you_to_one_hour_per_day/
- https://www.reddit.com/r/Ibispaintx/comments/1wwrt2s/does_anyone_think_i_pretty_sure_everyone_does_it/
- https://www.reddit.com/r/Ibispaintx/comments/16i73uy/new_animation_feature_only_allows_640x480_for/
- https://www.reddit.com/r/Ibispaintx/comments/1wayiov/new_audio_update_sucks/
- https://www.reddit.com/r/Ibispaintx/comments/hhcd1o/lag_problems/
- https://www.reddit.com/r/Ibispaintx/comments/1l9bigq/why_is_my_ibispaint_x_randomly_degrading_framerate/
- https://www.reddit.com/r/Ibispaintx/comments/1bah5i9/lasso_fill_too_laggy/
- https://www.reddit.com/r/Ibispaintx/comments/youjqq/my_art_file_crashed_and_it_wont_restore/
- https://www.reddit.com/r/Ibispaintx/comments/kjt1t1/i_lost_all_my_ibis_paint_x_data_when_reinstalling/
- https://www.reddit.com/r/Ibispaintx/comments/17cfahi/is_there_a_way_to_back_up_all_my_art_files_and/
- https://www.reddit.com/r/Ibispaintx/comments/1x61rzo/ibisxpaint_gallery_wipe/
- https://www.reddit.com/r/Ibispaintx/comments/1lidyts/ibispaint_keeps_auto_undoing_for_no_reason/
- https://www.reddit.com/r/Ibispaintx/comments/19f9gpe/strokes_keep_disappearing_after_second_finger/
- https://www.reddit.com/r/Ibispaintx/comments/1k88wg4/redo_shortcut_3_finger_tap_not_working/
- https://www.reddit.com/r/Ibispaintx/comments/1dtuazw/how_do_i_undo_this/
- https://www.reddit.com/r/Ibispaintx/comments/14zttch/can_i_get_back_a_version_of_my_drawing_prior_to/
- https://www.reddit.com/r/Ibispaintx/comments/1jx71es/does_anyone_know_how_i_can_fix_this_ive_ive_tried/
- https://www.reddit.com/r/Ibispaintx/comments/1r5s6wl/downloading_cloud_synced_works/
- https://www.reddit.com/r/IbispaintX/comments/13jtmr6/how_can_i_save_an_art_on_my_device_but_not_on/
- https://www.reddit.com/r/ArtistLounge/comments/1ns3jsq/procreate_vs_ibispaint/
- https://www.reddit.com/r/ArtistLounge/comments/140gbk7/procreate_or_ibis_paint_x_free_version/
- https://www.reddit.com/r/ArtistLounge/comments/1fzyava/is_it_normal_to_spend_this_much_time_into_your/
- https://www.reddit.com/r/ArtistLounge/comments/1j6txyd/does_anyone_know_how_to_make_art_high_qualityhd/
- https://www.reddit.com/r/Ibispaintx/comments/1avk8nt/how_can_i_do_less_tremble_traits/
- https://www.reddit.com/r/Ibispaintx/comments/181ti30/maxed_stabilizer_but_still_wobbly_lines/
- https://www.reddit.com/r/Ibispaintx/comments/1e2r3mi/do_you_draw_with_stabilizer_on/
- https://www.reddit.com/r/Ibispaintx/comments/1n8tm7z/would_you_recommend_stabilizer_for_beginner/
- https://www.reddit.com/r/Ibispaintx/comments/1wak3du/why_tf_are_the_brushes_now_acting_like_this_in/
- https://www.reddit.com/r/Ibispaintx/comments/1wb89r1/how_to_make_the_brushes_move_the_same_as_before/
- https://www.reddit.com/r/Ibispaintx/comments/1xeze2b/is_it_worth_it_to_update_ibis/
- https://www.reddit.com/r/Ibispaintx/comments/1sbthqp/new_ui_is_genuinely_crap/
- https://www.reddit.com/r/Ibispaintx/comments/1sh4bos/is_there_any_way_to_make_the_ui_bigger_i_dont/
- https://www.reddit.com/r/Ibispaintx/comments/1s4myc5/still_learning_what_do_these_buttons_mean/
- https://www.reddit.com/r/Ibispaintx/comments/1wb5orl/issue_with_floating_layer_window_after_latest/
- https://www.reddit.com/r/Ibispaintx/comments/1coxbw6/i_swear_this_used_to_be_different/
- https://www.reddit.com/r/Ibispaintx/comments/1l05vdy/what_did_they_do_with_the_line_tool_things/
- https://www.reddit.com/r/Ibispaintx/comments/1bet78x/anyone_else_having_issues_with_the_new_update/
- https://www.reddit.com/r/Ibispaintx/comments/1bdx3f1/how_do_i_stop_vector_layers_from_appearing/
- https://www.reddit.com/r/Ibispaintx/comments/1bis7a0/one_of_the_biggest_middle_fingers_ibis_paint_has/
- https://www.reddit.com/r/Ibispaintx/comments/iwtzpl/i_have_a_problem_with_exporting_files_as_psd/
- https://www.reddit.com/r/Ibispaintx/comments/vfoh7d/i_cant_export_psd_files_in_ibispaint/
- https://www.reddit.com/r/Ibispaintx/comments/1lc46bh/psd_file_not_having_layers_in_ibis_paint/
- https://www.reddit.com/r/Ibispaintx/comments/1th7e0i/how_to_export_this_way/
- https://www.reddit.com/r/Ibispaintx/comments/1sv3bav/save_as_layered_file/
- https://www.reddit.com/r/Ibispaintx/comments/1bw7z9p/help_ibis_paint_not_even_giving_me_the_option_to/
- https://www.reddit.com/r/DigitalArt/comments/13jjtrq/how_good_is_ibispaint_0/
- https://www.reddit.com/r/DigitalArt/comments/1qrznev/what_drawing_app_do_you_use_and_why/
- https://www.reddit.com/r/Ibispaintx/comments/17dvoaz/what_brushes_do_you_guys_use_to_color_and_shade/
- https://www.reddit.com/r/Ibispaintx/comments/1qdbley/why_procreate_is_favoured_usually_by_majority/
- https://www.reddit.com/r/DigitalPainting/comments/1apn1yx/procreate_or_ibis_paintx/
- https://www.reddit.com/r/DigitalPainting/comments/1aoxanp/advice_on_drawingapps_needed_which_one_to_choose/
- https://www.reddit.com/r/InfinitePainter/comments/1ta1l66/are_there_any_brushes_that_can_emulate_this_ibis/
- https://www.reddit.com/r/InfinitePainter/comments/12cvhh8/two_finger_undo_not_working/
- https://www.reddit.com/r/ClipStudio/comments/1gns029/switching_from_ibispaint_to_this_app_some_art_i/
- https://www.reddit.com/r/ClipStudio/comments/1o5dn9m/switching_programs_from_ibis_paint_x_to_clip/
- https://www.reddit.com/r/ClipStudio/comments/1v2jbwr/is_switching_from_ibis_paint_x_to_clip_studio/
- https://www.reddit.com/r/ClipStudio/comments/oteqyo/is_there_a_way_to_import_brushes_from_ibis_paint/
- https://www.reddit.com/r/ProCreate/comments/1obowvs/is_procreate_worth_the_buy/
- https://www.reddit.com/r/Artadvice/comments/1it9ipa/a_lot_of_people_have_told_me_to_get_procreate/
- https://www.reddit.com/r/Artadvice/comments/1wrqvrb/is_it_worth_it_to_switch_from_ibis_paint_x_to/
- https://www.reddit.com/r/arthelp/comments/1it9jfy/a_lot_of_people_have_told_me_to_get_procreate/
- https://www.reddit.com/r/Ibispaintx/comments/iuq2o3/finger_or_stylus/
- https://www.reddit.com/r/Ibispaintx/comments/1qwqxog/how_do_you_phone_artists_do_it/
- https://www.reddit.com/r/Ibispaintx/comments/1wtru16/can_i_use_just_my_finger_on_my_phone_to_draw/
- https://www.reddit.com/r/Ibispaintx/comments/1qa41yh/is_it_possible_to_create_something_like_this_with/
- https://www.reddit.com/r/Ibispaintx/comments/1aispi0/whats_the_max_amount_of_layers_you_guys_have_ever/
- https://www.reddit.com/r/Ibispaintx/comments/1ogiest/are_101_layers_normal/
- https://www.reddit.com/r/Ibispaintx/comments/gxli14/i_love_using_ibispaint_so_i_tried_pushing_it_to/
- https://www.reddit.com/r/Ibispaintx/comments/1gyyjl7/how_do_i_record_my_speedpaints_without_ads/
- https://www.reddit.com/r/Ibispaintx/comments/1tg1ydf/how_do_i_save_speedpaint_properly_post_explains/
- https://www.reddit.com/r/Ibispaintx/comments/1izlfo5/how_do_i_get_this_type_of_speedpaint_again_bad/
- https://www.reddit.com/r/Ibispaintx/comments/1rxw7q9/before_anything_please_do_not_send_hate_to_any/
- https://www.reddit.com/r/Ibispaintx/comments/1tkg0om/speedpaint_for_people_who_think_im_using_ai/
- https://www.reddit.com/r/krita/comments/1brv4r0/is_there_a_recording_or_timelapse_feature_like_in/
- https://www.reddit.com/r/Ibispaintx/comments/1ex9tsa/will_ibispaint_ever_add_folders/
- https://www.reddit.com/r/Ibispaintx/comments/18o5snp/we_need_folders_in_the_gallery_view/
- https://www.reddit.com/r/Ibispaintx/comments/1kropmy/is_there_a_way_to_sort_my_drawinga_into_folders/
- https://www.reddit.com/r/Ibispaintx/comments/1x6xdw6/does_anyone_know_how_to_sort_a_folder_when_you/
- https://www.reddit.com/r/Ibispaintx/comments/10fci7d/what_is_the_reference_window_how_do_i_use_it/
- https://www.reddit.com/r/Ibispaintx/comments/x50po3/weird_question_but_where_do_you_keep_your/
- https://www.reddit.com/r/Ibispaintx/comments/mrw406/i_finally_found_out_how_to_import_brushes_with_qr/
- https://www.reddit.com/r/Ibispaintx/comments/jxreoy/palm_rejection/
- https://www.reddit.com/r/Ibispaintx/comments/pzbmkt/palm_rejection_setting_not_there/
- https://www.reddit.com/r/Ibispaintx/comments/1w9w39n/this_feature_is_utterly_useless/
- https://www.reddit.com/r/Ibispaintx/comments/1wcmo84/i_havent_seen_nobody_talk_about_this_feature_yet/
- https://www.reddit.com/r/ArtistHate/comments/1m9r5yw/honestly_this_feature_shouldnt_be_premium/
- https://www.reddit.com/r/Ibispaintx/comments/xmfprf/wtf_%F0%9D%98%9E%F0%9D%98%A9%F0%9D%98%BA_moneys_being_made_off_me_from_just_using/
- https://www.reddit.com/r/Ibispaintx/comments/1be84gj/i_have_prime_whats_up_with_the_ad_is_this_a_new/
- https://www.reddit.com/r/Ibispaintx/comments/16iet66/question/
- https://www.reddit.com/r/Ibispaintx/comments/1scskms/i_aint_watchin_allat/
- https://www.reddit.com/r/Ibispaintx/comments/1mvdi8l/paid_version_vs_nonpaid/
- https://www.reddit.com/r/Ibispaintx/comments/1p0lq87/what_is_the_difference_between_these_two_apps/
- https://www.reddit.com/r/learnart/comments/11yfobo/finished_like_23_hours_worth_of_drawing_ibis/
- https://www.reddit.com/r/ArtfightProfiles/comments/1udaozt/im_hoping_to_do_a_couple_of_animated_attacks_this/

### Official ibisPaint
- https://ibispaint.com/newFeature.jsp?lang=en (premium/free feature split; 14.1.0 stabilizer)
- https://ibispaint.com/aboutCloud.jsp?lang=en (64MB free vs 20GB premium; 180-day deletion)
- https://ibispaint.com/lecture/index.jsp?no=151&lang=en (gestures/shortcuts)
- https://ibispaint.com/lecture/index.jsp?no=37&lang=en (text tool)
- https://x.com/ibisPaint/status/1775374692389654857 (12.0.3 layer-disappear fix, Apr 3 2024)
- https://x.com/ibisPaint/status/1621357447855357952 (Twitter login integration)
- https://www.facebook.com/ibisPaint/posts/im-not-used-to-the-new-brush-feel-in-ibispaint-you-can-always-switch-back-to-the/1558961899598316/ (legacy brush feel guidance)
- https://www.youtube.com/shorts/tzStCBfON9U (Artworks Folder, v12.2.0)

### App stores
- https://apps.apple.com/us/app/ibis-paint/id441179131?see-all=reviews
- https://apps.apple.com/no/app/441179131?see-all=reviews&platform=iphone
- https://apps.apple.com/gb/app/ibis-paint/id441179131?see-all=reviews
- https://play.google.com/store/apps/details?id=jp.ne.ibis.ibispaintx.app (4.4★; review excerpts via search)

### YouTube (metadata/comment excerpts via search)
- https://www.youtube.com/watch?v=Z0SAErwgXM8 (Kooleen, "IBIS PAINT THINGS I HATE", 498K views)
- https://www.youtube.com/watch?v=cQqcFPUApb8 (Kooleen, "ROASTING IBIS PAINT X")
- https://www.youtube.com/watch?v=NL8GtnGdHeU ("IBIS paint broke me...", 883 comments)
- https://www.youtube.com/watch?v=Ge27CTIj-L0 ("I Tried 6 FREE DRAWING APPS! Better than Ibispaint???", 277 comments)
- https://www.youtube.com/watch?v=rmvKQQLW70M ("PROCREATE vs. IBISPAINT: Which Is Better?")
- https://www.youtube.com/watch?v=u103kJEU2YI ("How To Stop Brush Lag")
- https://www.youtube.com/watch?v=JkTKOu0dqaU (Brad Colbow, "Everybody Wants me to Try Ibis Paint X")

### X/Twitter, Facebook, TikTok, Instagram, Lemon8, forums, expert reviews
- https://x.com/mistigri_0000 (Oct 3: "Every procreate tutorial is just 500 steps... 2 clicks on ibis paint", 1.7K likes; "DRAGGING LAYERS ALONE is such a pain")
- https://www.facebook.com/aki.art.669045/posts/yeah-ibis-paint-animation-and-audio-update-is-quite-ass-and-heres-my-thoughts-so/1068525729106081/ (animation/audio flaws)
- https://www.facebook.com/groups/ibispaintxartist/posts/1804114600759626/ (premium brush import limit)
- https://www.facebook.com/groups/ibispaintxartist/posts/535599484277817/ (lag/crash on open)
- https://www.facebook.com/groups/ibispaintxartist/posts/1616006109570477/ (5-year user praise)
- https://www.facebook.com/groups/ibispaintxmemes/posts/792163509505918/ (waterdrop/bevel love)
- https://www.facebook.com/fb-answers/ibis-paint-reviews/ (filters, palm rejection praise)
- https://www.facebook.com/fb-answers/daily-drawing-app-recommendations/ ("most people start with ibis Paint")
- https://www.tiktok.com/@serasphii/video/7320261808365882629 (7 years → finally ad-free)
- https://www.tiktok.com/@stinkmaster10/video/7682901259514416415 (premium 60fps animation)
- https://www.tiktok.com/@mattdartz/video/7680487328758123794 (paywall mistake rollback)
- https://www.tiktok.com/@skarelle_/video/7670150678743895318 (canvas lag fixes)
- https://www.instagram.com/reel/DZIntqdlJIe/ (ex-ibis user; 4h timer workaround)
- https://www.instagram.com/reel/DbBA4amj7-4/ (brush QR import)
- https://www.lemon8-app.com/@occultclassy/7490936967681655338 (timelapse praise)
- https://www.lemon8-app.com/@creepypasta_artist3/7463502991056929322 (tablet crashes)
- https://www.belltreeforums.com/threads/need-help-with-finding-a-good-stylus-for-tablet.558729/ (one-ad unlock praise)
- https://www.wattpad.com/1110489502-we-on-%E2%94%80-tips-and-rants-%EF%BD%9C-when-ibis-paint-x-lags (canvas-size lag thresholds)
- https://bilt.me/apps/ibis-paint-x (pricing model, pros/cons)
- https://www.creativebloq.com/buying-guides/best-drawing-app-for-android (15,000+ brushes; best free Android app)
- https://paintpal.fun/blog/is-ibis-paint-x-safe-for-kids (12+ rating; legitimate, well-made)