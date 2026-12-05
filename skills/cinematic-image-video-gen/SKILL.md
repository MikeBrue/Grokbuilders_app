---
name: cinematic-image-video-gen
description: >-
  Use when making cinematic stills or short video clips with GenerateImage and
  GenerateVideo: character-consistent pictures, start frames, empty location
  plates, and clips that cut together. Locked identity lines, named cameras,
  timed acting beats, part-by-part review.
---
# Cinematic image and video generation

**When to use:** the user wants a cinematic still, a character-consistent portrait, a location plate, a start frame, a short live-action or animated clip, or a scene built from several clips that must cut together. Not for charts, UI mockups, motion graphics, title cards, or slideshows.

Inspired by the published image-and-video workflow of schmede (@schmede_AI).

This skill is tool-agnostic in its craft, and is written for **GenerateImage** (stills) and **GenerateVideo** (clips). Rewrite image tags into the tool's syntax: GenerateImage is prompted as one `description` with `reference_image_paths` in attach order; GenerateVideo cites references as `<IMAGE_0>`, `<IMAGE_1>`, … (if `image_path` is also set, that start frame is `<IMAGE_0>` and references begin at `<IMAGE_1>`).

Do not generate an image or video unless the user explicitly asked for one.

---

## 1. Interview first (two or three questions at a time)

Do not write a prompt until you know:

1. **What to make:** a still, a start frame, an empty plate, one clip, or a scene of several clips? Live action or a drawn look?
2. **Who and where:** which characters, which outfit, which place and time of day, what happens, any spoken line.
3. **References on hand:** head sheets, body/outfit sheets, a room plate, a previous still or last frame? If not, make those first.
4. **Aspect and length:** stills for video are **16:9** at the highest quality offered; covers/posters may be **3:4** or **9:16**. Clips are **5–15 s** (GenerateVideo: 1–15 s, default 6). Ask before setting duration or resolution.

Then, for every generation, hand over: **attach these, in this order**; **settings**; and a **complete prompt** in a code block (no blanks left to fill). Two takes per prompt before judging it.

---

## 2. Rules that always apply

- **Plan the acting first, then the shots.** Write who speaks, where each person looks, and one clear physical action per person, before choosing a camera.
- **Identity comes from sheets, not adjectives.** Attach a head sheet (and a body or outfit sheet when the figure or clothes show). In the prompt, paste one short identity line (face, eyes, hair) exactly, every time. Extra face or outfit adjectives fight the picture.
- **Describe what the camera sees, in positive words.** Say what is there, not what isn't. One short exclusion at the end is fine (`No text, no watermark.`).
- **Facing and gaze in frame terms only:** "toward frame RIGHT", "faces the RIGHT edge of the frame". Never mix "her left" with "frame left".
- **Size feelings small:** "very slightly", "a fraction", "only just", "small and held in", "barely". Over-acting is the common failure. The eyes do the work; the head stays put unless a turn has its own time window.
- **Never write "blush" or "flush"** — it paints the face red. Act embarrassment (eyes drop, a hand to the neck).
- **Don't name a lamp,** even to forbid it; you get lamps. Write "a warm glow from somewhere out of sight".
- **Hands stay simple:** empty, resting, or out of frame. Hands juggling small props break.
- **A withheld or refused render is a rate, not a verdict.** Resend the identical job once before changing anything. After two failures, change one cause at a time.
- **A fix on a picture goes back to the original, not onto the last edit.** Chained edits get "deep fried": crunchy texture, waxy skin, drifting colour.
- **One look line per scene, pasted word for word into every shot** of that scene, or the grade drifts.
- **Cast only who the camera sees.** A named or attached person tends to appear. Every listener in frame gets a gaze and a state, or they turn to the speaker.
- **Real names only inside spoken lines** if a filter is twitchy; elsewhere say THE YOUNG WOMAN / THE YOUNG MAN, or a neutral look-name ("Platinum-Haired Woman").
- **Lines in double quotes, nothing else in double quotes** on a tool that speaks quoted text. Pronunciation hints sit outside the quotes: `She pronounces <name> as <respelling>.`
- **No captions, no subtitles, no on-screen text, no watermark,** unless the still is specifically a letter, sign, or end card.
- **Music goes on in the edit.** Every video prompt ends with the no-music stack, word for word.

---

## 3. Character consistency (sheets and saved looks)

Build a small kit per character, one folder each, 16:9 JPEGs on black:

| File | What it is | When to attach |
|---|---|---|
| `head.jpg` | Two floating heads on pure black: LEFT a three-quarter front, RIGHT a straight rear. Neck fades into black halfway down. | Every gen where the face shows. Always the identity image. |
| `head_front.jpg` | The front view alone, cut from the sheet | Tools with one identity slot, or tools that copy the whole picture (two of her, or a black background in the scene). |
| `body.jpg` | Three-panel "simple headless" outfit sheet | Whenever the figure or clothes show, with the head. |
| Outfit sheets | Same three-panel layout in another outfit | In place of `body.jpg` when they wear that outfit. |
| Style variant (`anime_head`, `anime_body`) | A drawn version of the same person | Drawn looks only. Never mix drawn and realistic sheets in one gen. |

**Three-panel body layout, same scale, pure black:**
- LEFT: the outfit full length, three-quarter front, on an invisible person — no head and no neck, the collar standing around an empty opening, hands empty at the sides.
- MIDDLE: full length from straight behind, WITH the head and hair.
- RIGHT: a head-and-shoulders close-up, cropped at the chest, face turned three-quarters.

**Attach order**
- Still or video shot: head first, then body or outfit sheet. If the picture is built on a room plate or a frame, **that plate or frame goes first**.
- A new outfit sheet: existing body sheet first (layout only), head second. Itemise the outfit "identical in all three panels". Start from the clean body and head, never from an edit of an edit.
- For video, the scene still goes first when there is one: the first image pulls hardest, and a sheet makes a poor opening frame.

**Saved-character / kit description** (when a tool stores a character): only what a camera sees. Build, face, eyes and hair first, then the outfit item by item. Keep the face-and-hair words identical across one character's outfits; swap only the clothes. No expression, no mood, no names, no time of day, no place. Name the save by look, not by a famous name.

**A new head sheet:** take only the head from the source; "nothing below her neck carries over". Never write "no shirt" — describe what IS there ("below that there is only black"). Never use a sheet that shows a collar as a layout reference. A new hairstyle: make the new head sheet first, then the outfit sheet from that head.

**Voice, if the tool takes audio:** one clean sentence, about 3 seconds, no names or catchphrases in the line, a little room tone either side, short fades, export WAV. One speaker gets only their own ref; two speakers get both, and each line is said on a shot where only the speaker's face is on screen. A silent clip gets no refs, or someone starts talking. GenerateVideo does not take audio files: drop the ref, use a written voice sentence only if the clip must speak, and plan to lay finished audio in the edit.

---

## 4. Stills — GenerateImage workflow

**Settings:** `aspect_ratio` **16:9** for anything that will become a video frame (9:16 for a vertical, 3:4 for a poster-like still). Highest quality the tool offers. Put references in `reference_image_paths` in the order the prompt names them.

**Write a brief to a cinematographer, in plain sentences.** No "masterpiece, 8k" tag soup. A named lens, a named light, and "real skin texture, fine film grain" do the work. About 100–250 words; critical things first, and repeat the one that must survive in the last line. Label every attached image by number and role at the top.

**Trust the references.** Don't re-describe a face, hair or outfit the images already show, except for the short locked identity line. Describe only what is small and new: where she is, pose, expression, light. Small details (a necklace, glasses, a scar, a hair pin) drop out unless named in every prompt where they should show.

**An ordinary, absorbed moment reads as real:** reading, waiting, listening; eyes off the camera; one natural light with a reason to be there; background "softly out of focus". Stills, not mid-action — mid-jump and tangled poses break legs and hands.

**Empty location plates.** Make and approve ONE master plate first: wide, empty of people, a named lens, no text. Get other angles FROM it: "The camera turns, the room does not." Say, left to right, what the new frame shows. A door that will open during a shot is closed in its plate. A plate whose two far ends look alike will morph. Keep a clean version of every plate; dress copies (props, a lit fire) from the clean one.

**Putting people into a plate.** A plate with a character already in it degrades that face — leave them out and let the sheets carry them. "Keep `<IMAGE_0>` exactly as the room and the camera", name two or three landmarks, then one line per person: where (against a landmark, not "on the left"), which way they face in frame terms, what they are doing, their expression, and where the room's light falls on them ("not the studio light of the reference sheets"). Wides with three or more people go wrong: make close and two-person frames first; do the wide last. When placement fails, composite by hand, then run a heal edit (template below).

**Edits.** The shape that works: "Use [Image 1] as the frame. Change only this: … Keep everything else exactly the same." Describe the end state, not the move ("the trunk is gone: bare flagstone floor where it stood"). Several changes go in ONE edit, numbered. Removals stay short — a long description of the thing to remove keeps it in the picture. If it adds what you asked it to remove, stop rewording after two failures and try a shorter delete prompt, or paint it out by hand.

**A tiny face in a wide frame.** Don't ask the whole frame to sharpen it. Crop a square around the head, repair the crop against the head sheet, paste it back, feather the seam.

**Text in the picture** (a letter, a sign, an end card): the exact text on its own lines, in quotes, introduced by "it reads exactly:". Spell hard names letter by letter. Name the lettering ("elegant handwritten dark ink"). End with "No other text anywhere." Make it physically possible (a cover title only shows if the book is closed, cover up). Fix one wrong letter with a same-model edit that preserves everything else.

**Look lines** (pick one and keep it for the whole scene):

- Live action, interior: `Kodak 5219 film stock, fine grain, gentle halation, rich deep shadows, photorealistic.`
- Opening sentence: `A cinematic wide film still, shot on an ARRI Alexa Mini with a 32mm lens.`
- Live action, another world: `A photorealistic cinematic still from a [genre, era, setting] film, shot on 35mm film: [grade and light], a shallow depth of field and fine film grain.`
- Close a simple live-action still with: `A medium shot from the waist up, at her eye level, shallow depth of field, [the light], film grain.`
- Anime / drawn: name the style at the start and again in the last line. Call it "an illustration". Avoid "frame", "screenshot" or "screencap" (they bring letterbox bars and fake subtitles). Add "a full-bleed frame, edge to edge, no black borders". "Anamorphic" can also bring black bars — ask for shallow depth of field and oval bokeh instead.
- Avoid naming a light source near a face. Write "a warm glow from somewhere out of sight".

**Chat-hosted image models** (if the user is pasting into ChatGPT or Gemini themselves): a new chat per character, and "Generate this image using my prompt verbatim:" on the first line.

---

## 5. Video — GenerateVideo workflow

GenerateVideo can run four useful modes. Pick the one that matches the shot:

| Mode | Inputs | Use it for |
|---|---|---|
| **Image-to-video** | `image_path` (the still is frame one) | A reaction close-up, b-roll, or re-reading one line from a frame you like. Prompt may be brief but should still lock camera, colour, and what changes. |
| **Reference-to-video** | `reference_image_paths` (up to 14), cited as `<IMAGE_0>`, `<IMAGE_1>`… | Dialogue, two people, a room held from sheets and plates. References guide look; they are not frames. |
| **First and last frame** | `image_path` + `last_frame_path` | A move that must land on a known end state (the last frame of the previous kept take). Same image on both ends makes a loop. |
| **Text-to-video** | prompt only | Only when no sheets or frames exist yet. Identity will drift — make stills first instead, then animate them. |

`keyframes` can pin up to four images at timestamps inside the clip. Prefer them for moments the clip must hit; pin the ends with `image_path` / `last_frame_path` instead.

**Limits to respect.** Duration 1–15 s. Default 6; use 8–15 for a line plus a hold, 5–8 for an insert or a single reaction. Aspect 16:9 unless the still dictates otherwise. 1080p is only for text-to-video and plain image-to-video (no last frame, no keyframes, no references); reference-heavy jobs should be asked at 720p. Call the tool once per clip. This tool is not for motion graphics, title cards, or exact typography, and it may not honour mid-clip hard cuts or exact beat timing — **prefer one continuous shot per generation** and cut in the editor. Write timed beats anyway: they still steer the performance, even if the cuts are assembled later.

**The prompt, in this order:**

1. The look line, then the count and the language: `Live-action film footage: <place, time of day>. Real-time, no slow motion. ONE CONTINUOUS SHOT.` (Or, on a tool that has kept hard cuts: `3 SHOTS, 2 HARD CUTS.`) For a grave scene: `Photorealistic live-action film footage, a prestige drama played completely straight: <place>.` Anime adds: `Motion is crisp and snappy: each figure hits a pose hard and holds a beat.`
2. The cast: one line per visible person, identity or look line exact, then a colon and the mood for this clip (the **state clause**). Rewrite the state each clip so the mood travels across a scene.
3. `CRITICAL` lines in capitals, one per thing that must hold the whole clip: who is alone, who stays seated, that quoted lines are spoken in order by the one named for them, hands, what is behind each person, that the camera is locked off. A state stated once reverts; hold it here and repeat it in the beats where it matters.
4. `THE PLACE:` who is LEFT and RIGHT, who faces whom, where each looks, the light. Then a line per person with a gaze and a state, ending "her lips closed whenever she isn't speaking".
5. Image-role lines: one sentence per image saying its job (fight the frame, or reproduce it — below).
6. Voices: a written voice sentence only if there is no audio ref and the clip must speak. Otherwise, or for a silent clip: `Nobody speaks.` plus a CRITICAL that lips stay closed.
7. Timed shots and beats, `END.` on the last beat. Leave about 2 s of held look after the last line (**silent headroom**).
8. `All motion natural and weighty.`
9. The audio line, then the no-music stack, then the no-captions line.

**Say each image's job.**

- **Fight the frame (the default):** the still gives place, look and light; every camera is new and closer:
  `THE PLACE: <IMAGE_0> is where they are, how they look and the light, for that only: every camera here is a new, closer angle.`
- **Reproduce it on purpose** when a first frame must be exact (image-to-video, a matched cut, continuing from the previous last frame):
  `<IMAGE_0> is the shot, and the clip opens exactly on it: <framing, who is where, where they look, what is behind them>.`
- **Background plates:** `<IMAGE_1> is what is behind her, seen from his side; <IMAGE_2> is what is behind him, seen from her side.`
- A sad close-up used as the first image can flatten or deepen a voice — use a calmer still when you need a bright read. Dust or debris caught mid-air can stall the clip on that pose.

**Shots and motion**

- Build from close-ups and inserts. Medium shots lose face quality. Use a wide only to establish, briefly.
- Each shot gets its own named camera and lens (85mm for singles, shallower focus). "The camera parked" / "locked off" unless a move is the point.
- Beats of 0.5–2 s, one tell or one spoken phrase each. A line gets its own beat, opened by a short cue ending in a colon (`She says, lightly:`), then `Her lips close; the faint smile stays.`
- Time it honestly: a look and two short lines take about 5 s; keep speech to about 10–12 s of a 15 s clip. Pack the seconds — long beats with tiny actions come out slow and floaty.
- **One mover per shot,** moving only toward or away from the camera, against fixed landmarks ("she walks from the door, past the fireplace, to the armchair"). Left and right words for movement fall apart once two or three people are in frame. Left and right for where someone LOOKS work, in capitals.
- **The 180-degree rule:** keep every camera on one side of the line through the two people talking, so each always occupies the same screen side and looks the other way. Write every look as a screen direction. A reverse angle is "the opposite angle".
- Over-the-shoulder singles for dialogue: only the speaker's face is sharp; the listener is a soft shoulder and hair at the frame edge. An off-screen line lands on whichever mouth is on screen — never write a line for someone the camera can't see.
- Camera locked steady while anyone talks; looks and turns go before the line.
- State that must hold is said twice: a CRITICAL at the top, and again in the beat.
- Never the same framing twice in a row across a cut. A repeat, when needed, is "the same camera as SHOT 1".
- Look-alikes in one frame get a guard line: `CRITICAL: THEY ARE TWO DIFFERENT YOUNG MEN, EACH WITH HIS OWN FACE AND HAIR THE WHOLE TIME.` Give heights in words too.
- Restate what must keep moving in each shot ("snow falling outside, steadily and visibly moving past the glass").
- Image-to-video: everything that must stay the same is already in the still. Change ONE thing. Never ask for less than the still shows (asking a smiling frame for a fainter smile made her drop it). One locked-off camera; no edit words (punch-in, insert, cutaway), which invite a cut. Add a CRITICAL that the still's brightness and colour hold.

**The four acting slots** (fill all four):

1. **State clause** in the cast line — the mood for the whole clip, after the colon. An undertone goes in once, here, never in every line cue. Across a scene, rewrite it so the arc travels: dryness giving way to delight, then concern rising under the dryness.
2. **Line cue** before each quoted line, ending in a colon, changed every line: `dry, exasperated:` / `softly, kindly:`.
3. **Physical tells** in the beats — one tell per beat, inside 0.5–2 s: a swallow, the jaw, the chin, a breath out through the nose, where the eyes go.
4. **Written voice** (only with no audio ref): a short sentence that can end on this clip's mood. Crying, laughter and anger are half sound: add "her breath hitching", "a wet sniff", "one stifled sob".

Write the feeling with the effort to hide it ("on the verge of tears, but none falls"). Write a change as a change, both ends and the turn. Give the eyes a place in every beat. A smile is said once per beat, never in a CRITICAL line. Linked cause and reaction belong in one clip. Mild delivery cues pass ("dry", "cool", "Delighted, she says"); strong ones just before a line (`quiet`, `whisper`, `trembling`) can bend a cloned voice — then write a plain `She says:` and keep the acting physical.

**Acting wordings that have been kept** (copy the wording, change only names and screen sides):

- Cool mask: `Cool and composed: her face is a calm, posh mask that gives nothing away, not happy; she never smiles.`
- Contempt: `Cool and dismissive: her face is a bored, posh, superior mask with a subtle annoyance under it, not happy; she never smiles.` / `(5.5-7s) Her gaze rolls up toward the ceiling, faintly put out; her head does not move.`
- Smug: `(1.5-3s) The corner of her mouth curls into a small, satisfied smile.` Once per clip at most.
- Lazy amusement: `The faintest smile, slow and lazy, her lips closed; her face settles into a cool, lazy composure; only her eyes show she is thinking.` Put a trace of the smile in every beat of hers, or she reads as gloomy. On a start frame that already smiles, ask for more, never less: `She smiles a little wider, her lips closed`.
- Genuine warmth: `the faintest hint of a genuine smile, only at the corners of her mouth.`
- Held-in fury: `Tonight the annoyance under it is fury, held down hard.` / `Her frustration stays small and held in: her jaw tightens, her lips thin, nothing more.`
- Hurt: `The inner ends of her brows lift and her chin tightens: on the verge of tears, but none falls.`
- Crying: build the face part by part as a sequence (brow, chin, mouth, tears, breath). State the history and that no one is watching. Hide half the face for big sobs. Restate the crying in every shot, or she sits there neutral on the reverse.
- Shock: one sharp move at an exact time, then stillness. Name what drops or stops.
- Embarrassment: no blush words. `He hears what he just said; his eyes drop to his clasped hands.`
- Thinking: `(4.2-5.8s) Still lazily amused on the surface, she goes very still; her eyes narrow very slightly, a thought behind them.`
- Concern (give it 2–4 s): `Slowly and subtly, concern grows in his face: his brows draw together very slightly, his eyes soften.`
- Whisper: the tension in the state, the whisper in the cue, `barely moving her lips`.
- Grave scenes only, a restraint CRITICAL: `CRITICAL: HER PERFORMANCE IS RESTRAINED AND UNDERPLAYED: HER FACE CHANGES ONLY VERY SLIGHTLY.` It flattens playful amusement — skip it there.
- Nod: `the way a person keeps looking at someone while answering them with a nod or a shake of the head`. A frozen body plus mechanical turn words reads as a robot.

---

## 6. Building a scene from separate clips

Every clip is generated on its own; the engine remembers nothing. Carry the continuity yourself.

1. Lock the text and the acting beats.
2. A top-down plan of the room (walls, door, window, furniture, who sits or stands, who must see what). Pick the camera side (180-degree rule), then make **one empty plate per camera angle**, usually three: behind one person, behind the other, and a wide from the side. The plates must agree.
3. Optional staged anchor: one still of the room with everyone in place, for positions and light only, never as a frame to copy unless you are in reproduce-the-frame mode.
4. Test ONE clip and settle voice, faces, and filters on it.
5. Plan every clip on paper: overlaps, end states, shot sizes that never repeat back to back.
6. Generate one clip at a time. Before writing clip 2, read the last frame of the kept take and note, per person: where they are, posture, hands, what they hold, where they look, hair and clothing. Clip 2 opens on exactly that. A kept frame can be the next start frame or `last_frame_path`; if used with a look plate, the look plate goes first among references.
7. A detail that drifts (a loose strand, a scarf end, a pin) must be on screen in shot 1 of every clip.
8. Split the scene into clips of about 10–12 s of speech. **Overlap at the cut points:** each clip opens by repeating the last line of the clip before, on the same framing, so the edit has a handle on both sides.
9. After the last line, about 2 s of held look with nobody speaking.
10. Name kept takes in story order (`01_up-late_a.mp4`). The takes are raw material: use part of a take, stitch across takes, trim the heads. Music, and any better line from another take, go on in the edit.

Keep a prop list per clip. If a prop should stay away, no word and no image of it go anywhere in that gen.

---

## 7. Prompt templates

Rewrite `[Image 1]` / `<IMAGE_0>` into the tool's syntax. Fill only the angle-bracket slots; keep the rest.

### 7.1 Head sheet (GenerateImage, 16:9)

Attach: `[Image 1]` = a source head, frame, or photo. Take only the head.

```
[Image 1] is the person to make a head reference of: take only her head, her face, her hair and any glasses or earrings, exactly as [Image 1] shows them; nothing below her neck carries over.

A photoreal head reference plate: one image, a plain pure black background, two panels side by side at the same scale, each a floating head.
LEFT: a three-quarter front view of her head and neck, her face turned three-quarters toward the RIGHT edge of the frame, a calm, neutral expression.
RIGHT: a straight rear view of her head and neck, showing her hair from directly behind.
In both views her neck fades softly into the black background halfway down its length, her hair fades into the black with it, and below that there is only black.

Her face, eye colour, hair and skin exactly as in [Image 1]. A real person photographed in a studio, not a CGI render. Soft studio light with a subtle rim light on her hair; true skin texture.

Exactly two views of one head. No border, no frame, edge to edge. No text, no labels, no watermark.
```

For a brand-new face, drop `[Image 1]` and describe build, face shape, nose, mouth, eyes, brows, skin, and the hair as "the first thing you notice". For a drawn head, drop "photoreal" and replace the photo sentence with the style.

### 7.2 Character in a scene / start frame (GenerateImage, 16:9)

Attach: `[Image 1]` head, `[Image 2]` body or outfit. With a room plate, attach it first and say "Keep [Image 1] exactly as the room and the camera", then number the sheets after it.

```
[Image 1] is the head reference of the woman, for her face and hair only, NOT the angle of her head or its lighting. [Image 2] is her outfit, for the clothes and her figure only.

A photorealistic cinematic film still, 50mm lens, shallow depth of field: <the place, the time of day>. The woman from [Image 1] — <identity line: her face, her eye colour and her hair> — wearing the outfit from [Image 2], stands in the RIGHT half of the frame, seen from the waist up, three-quarters toward the camera, her eyes on something to the LEFT of the frame. Her face is cool and still, her lips closed. Beyond her, soft: <two or three landmarks and the light>. Real skin texture, fine film grain. She is the only person in the image. No text, no watermark.
```

A slightly longer live-action still, same binding, absorbed activity:

```
The woman from [Image 1] — <identity line> — wearing the outfit from [Image 2]: <itemised clothes>. She sits at a long oak table in an old stone library at night, reading a heavy open book, both hands resting flat on its pages, the faintest frown of concentration. The only light is a warm glow from somewhere out of sight, warm on one side of her face; the tall shelves behind her fall softly out of focus into shadow. A medium shot from the waist up, at her eye level, shallow depth of field, film grain. No text.
```

### 7.3 Edit, heal, delete, remaster, face repair

**One-change edit:**

```
Use [Image 1] as the frame. Change only this: <end state>. Keep everything else exactly the same: the camera, the framing, every person, face, expression, pose and costume, the room, the light and the colours. No text, no watermark.
```

**Delete a stubborn object:**

```
Edit [Image 1]. In the <panel or area>, delete the <object, exactly: its colour and which side, "the viewer's left">. In its place show <what is behind it>. Keep <the parts that must stay> and everything else exactly the same.
```

**Remaster a soft video frame** (attach the frame as `[Image 1]`, the head sheet as `[Image 2]`):

```
[Image 1] is a frame from a video clip. [Image 2] is the head reference of the woman in it, for her face and hair only, NOT the angle of her head or its lighting.

Remaster [Image 1] as a clean, sharp, high-detail film still. Keep EVERYTHING exactly the same: the camera, the framing, every person, face, expression, pose and costume, the room, and above all the same lighting and colour grade: the same exposure, the same shadow depth, the same colours. Do not brighten it, add contrast or regrade it. Only the image quality changes: real skin, hair and fabric texture, crisp edges, no video softness or smearing. Her face and hair exactly as in [Image 2].

Fine film grain. No text, no watermark.
```

**Repair a cropped face** (1:1 crop; `[Image 1]` = the crop, `[Image 2]` = the head sheet):

```
[Image 1] is a close crop of a film frame. Keep it exactly: the framing, the pose, the angle of her head, the light, the colour and the grain. Repair only her face so it is sharp and clean, her face and hair exactly as in [Image 2]. [Image 2] gives only her face and hair, NOT the angle of her head or its lighting.
```

**Heal a composite:**

```
[Image 1] is this exact frame: keep everyone exactly as they are, at exactly their size and in exactly their place. Only repair a rough composite so it looks like one real photograph: no cut-out edges or halos, feet resting naturally on the floor, their edges taking the scene's light, grain and focus.
```

### 7.4 Image-to-video, one still, locked camera (GenerateVideo: `image_path`)

The still is frame one. Change one thing. 5–10 s, 16:9, two takes.

```
Live-action film footage: <the place, the time of day>. Real-time, no slow motion. ONE CONTINUOUS SHOT.

[Image 1] is the shot, and the clip opens exactly on it: <what the still shows: framing, who is where, where she looks, what is behind her>.
THE YOUNG WOMAN is the woman in [Image 1], <her look line and, if needed, her written voice line>.
She pronounces <name> as <respelling>.
CRITICAL: ONE CONTINUOUS SHOT: THE CAMERA IS LOCKED OFF AND HOLDS STILL, AND SHE STAYS FRAMED EXACTLY AS IN [Image 1] FROM START TO END.
CRITICAL: SHE IS THE ONLY ONE WHO SPEAKS.
CRITICAL: THE BRIGHTNESS AND COLOUR OF [Image 1] HOLD FROM THE FIRST FRAME TO THE LAST.

(0-1s) Exactly [Image 1]: <one small tell>, her lips closed.
(1-3s) She says, <a short cue>: "<the line>"
(3-4s) Her lips close; <the feeling, small>.
(4-5s) She holds, her eyes <where>. END.

All motion natural and weighty.

Audio: her voice, clear in <the place>; <one or two real sounds>. NO MUSIC. NO BGM. NO SOUNDTRACK. Absolutely zero music throughout.

No captions, subtitles, on-screen text or watermark.
```

For a silent clip, replace the spoken beat with a tell, delete the voice line and the "only one who speaks" CRITICAL, and add `Nobody speaks.`

If the single image is a **reference** rather than frame one, do not open with "Exactly [Image 1]": write `THE PLACE:` and `THE SHOT: a CLOSE-UP on her, 85mm, the camera parked; she looks toward frame RIGHT.`, and drop the brightness CRITICAL, or the tool will copy a head on black.

### 7.5 One-take oner, reproducing a first frame (reference or image-to-video)

```
Photorealistic live-action film footage, a prestige drama played completely straight: <place>. Real-time, no slow motion. ONE CONTINUOUS SHOT.

THE YOUNG WOMAN, <look line>. <state clause: mood, sized small, with the effort to hide it>.
CRITICAL: ONE CONTINUOUS SHOT, THE CAMERA PARKED, HOLDING EXACTLY THE FRAMING OF [Image 1] FROM START TO END.
CRITICAL: SHE STAYS EXACTLY WHERE SHE STANDS IN [Image 1]; ONLY HER EYES AND HER HEAD MOVE.
CRITICAL: SHE SPEAKS ONLY THE QUOTED LINE, WORD FOR WORD; BEFORE IT AND AFTER IT, HER LIPS STAY CLOSED.

THE PLACE: [Image 1] is the shot. <who is in the foreground, the light and its direction>.

THE SHOT: a MEDIUM SHOT on her, framed exactly like [Image 1], the camera parked; behind her, <landmark>.
(0-1s) Exactly [Image 1], but her eyes are closed: she stands very still, composed, breathing evenly.
(1-1.8s) She opens her eyes, unhurried; <the change in her face>.
(1.8-2.6s) She turns only her head, toward frame RIGHT, her eyes coming down.
(2.6-5s) She says, low and deliberate, every word measured: "<the line>"
(5-8s) She holds the look, her lips closed, still, her eyes toward frame RIGHT. END.

All motion natural and weighty.

Audio: her voice, low and close, in the quiet; then only <one real sound>. NO MUSIC. NO BGM. NO SOUNDTRACK. Absolutely zero music throughout.

No captions, subtitles, on-screen text or watermark.
```

### 7.6 Short concern close-up (one shot, written voice)

```
Live-action film footage, cinematic: <place, time of day>. Real-time, no slow motion. ONE CONTINUOUS SHOT.

THE YOUNG MAN is seated, sitting back, his forearms on the armrests: quiet and still. THE YOUNG WOMAN is seated beside him, nearest the camera, only a soft sliver of her hair in frame.
VOICES: THE YOUNG MAN speaks once, in a quiet, low young man's voice.
THE LOOK: 85mm lens, shallow depth of field, gentle film grain; the fire's warm light on his face; low-key, rich and quiet.
CRITICAL: THE SHOT IS A CLOSE-UP ON HIM OVER HER SHOULDER, MUCH TIGHTER THAN THE ANCHOR IMAGE: ONLY A SOFT SLIVER OF HER HAIR AT THE FRAME RIGHT EDGE; HIS FACE SHARP; PLAIN WALL BEHIND HIM. [Image 1] IS THE ANCHOR: WHERE THEY SIT AND HOW THE ROOM LOOKS, NEVER THE CAMERA.
CRITICAL: HIS EYES STAY ON HER, OFF TO FRAME RIGHT, JUST OFF THE LENS, THE WHOLE TIME. THE QUOTED LINE IS SPOKEN WORD FOR WORD BY HIM ON HIS OWN MOUTH. EVERYTHING ON HIS FACE IS SUBTLE.

THE SHOT:
(0-2.4s) He looks at her in the silence. Slowly and subtly, concern grows in his face: his brows draw together very slightly, his eyes soften.
(2.4-3.2s) He says, gently: "You all right?"
(3.2-5s) He holds his eyes on her, still, in the silence; the fire crackles. END.

All motion natural and weighty.

Audio: the quiet of the room; the fire crackling and settling. NO MUSIC. NO BGM. NO SOUNDTRACK. Absolutely zero music throughout.

No captions, subtitles, on-screen text or watermark.
```

### 7.7 Two-speaker exchange, over-the-shoulder singles

Use this as a **shot list and performance guide**. On GenerateVideo, prefer generating each single as its own continuous clip (5–8 s) and cutting them together, rather than trusting mid-clip hard cuts. On a tool that has kept two or three hard cuts in one gen, keep the `3 SHOTS, 2 HARD CUTS` header.

Attach a staged still first, then character sheets or saved characters, then a plate for what is behind each person.

```
Live-action film footage: <place, time of day>. Real-time, no slow motion. 3 SHOTS, 2 HARD CUTS.

THE YOUNG WOMAN, <look line>: she plays it cool.
THE SECOND WOMAN, <look line>: unhurried and hard to impress.
CRITICAL: THESE TWO ARE ALONE AT THE TABLE; BOTH STAY SEATED THE WHOLE TIME, LOOKING AT EACH OTHER.
CRITICAL: EVERY QUOTED LINE IS SPOKEN, IN ORDER, WORD FOR WORD, EACH BY THE ONE NAMED FOR IT; THE OTHER'S LIPS STAY CLOSED; AFTER THE LAST LINE, BOTH STAY SILENT TO THE END.
CRITICAL: HER HANDS STAY TOGETHER IN HER LAP; THE OTHER'S HANDS STAY FLAT ON THE TABLE; THE TABLE IS BARE.

THE PLACE: [Image 1] is where they are, how they look and the light, for that only: every camera here is a new, closer angle. She sits at the LEFT, the other at the RIGHT, facing each other; one looks LEFT, one looks RIGHT. [Image 2] is what is behind the woman on the right; [Image 3] is what is behind the woman on the left. The light: a warm glow from somewhere out of sight, and the cold blue of the night.

SHOT 1 (0-2.2s): a CLOSE-UP on the woman at RIGHT, 85mm, shallow focus, the camera parked, over the other woman's shoulder, her hair a soft blur at the LEFT edge of the frame; behind her, soft, exactly [Image 2]'s view. She looks toward the LEFT.
(0-0.4s) Leaning forward on her hands on the table, she looks at her.
(0.4-2.2s) She says, dry, said like a statement: "<line 1>"
HARD CUT.
SHOT 2 (2.2-3.4s): the opposite angle, a CLOSE-UP on the woman at LEFT, 85mm, over the other woman's shoulder; behind her, soft, exactly [Image 3]'s view. She looks toward the RIGHT.
(2.2-2.6s) Her faint, lazy smile, she looks at her, only half listening.
(2.6-3.4s) She says, a lazy hum through her smile: "Mm."
HARD CUT.
SHOT 3 (3.4-6s): the same camera as SHOT 1.
(3.4-3.8s) She leans in a little more.
(3.8-5.4s) She says, flat and pointed: "<line 2>"
(5.4-6s) Her lips close; she keeps the look, toward frame LEFT. END.

All motion natural and weighty.

Audio: their two voices, clear in the quiet; the faint hush of the room. NO MUSIC. NO BGM. NO SOUNDTRACK. Absolutely zero music throughout.

No captions, subtitles, on-screen text or watermark.
```

---

## 8. Review and fix

Ask what came out **part by part** ("her face right? the voice? the line? the camera? the light?"), not just "good or bad". Then:

- A one-off fluke: run the same prompt again.
- The same failure twice: change the cause (the reference, the wording, or the shot), one thing at a time.
- Fix the named problem only; keep everything that worked.
- Iterate on the best take's prompt. Rebuilding the whole approach mid-way usually makes things worse.

| Symptom | Fix |
|---|---|
| Face drifts from the sheet | Delete extra face/hair/clothes words; scope the image ("use ONLY her head"); drop extra images; paste the identity line exactly. |
| A person comes out as a copy of another | Every person gets their own head and outfit images, each scoped to them. |
| Two of her, or a black background in the scene | Use `head_front.jpg`; "She is the only person in the image."; describe the setting more. |
| Necklace, glasses, pin or scar missing | Name it in this prompt, every time. |
| Black bars / letterbox | Remove "anamorphic", "frame", "screencap"; add "a full-bleed frame, edge to edge, no black borders". |
| Lamps keep appearing | Remove every lamp word; "a warm glow from somewhere out of sight". |
| Faces the wrong way | Frame terms, wrong side named. Still wrong: flip a copy of the head sheet left to right (never flip lettering). |
| Characters look pasted on, studio-lit | Say where the room's light falls on them; "not the studio light of the reference sheets". |
| Picture grows contrasty, waxy, crunchy | Chained edits. Back to the clean original; one combined edit. |
| It adds what you asked it to remove | Shorter delete prompt on a fresh pass from the original, or paint it out. |
| Bad hands, again | Change the pose: hands empty and resting, folded, or out of frame. Don't reroll the same grip. |
| A small prop renders huge | Give its size in words ("about the size of a deck of cards"), or crop, edit, paste back. |
| Looks posed or staged | An ordinary, absorbed activity; eyes off the camera; one motivated light. |
| Clip copies the still's framing | "for that only: every camera here is a new, closer angle"; a named camera per shot. |
| Clip stalls on a pose | Calmer still; a beat no image shows; shorter beats, more action per second. |
| A oner cuts | Oner header, "the camera" singular, camera CRITICAL, no edit words. |
| Listener turns to the speaker | A gaze and a state for each listener. |
| Wrong mouth speaks | Put the speaker on screen; "the other's lips stay closed"; one speaker per shot. |
| A state slips back mid-clip | CRITICAL at the top plus the same words in the beat. |
| Someone walks into a wall | One mover per shot, toward or away from the camera, against landmarks. |
| Two look-alikes merge | The two-different-people CRITICAL; heights in words; crop one out of frame. |
| Face painted red | Drop "blush" and "flush"; act it out. |
| Overacted | Size words ("very slightly"); grave scenes only, the restraint CRITICAL. |
| Slow, floaty motion | Shorter beats, more action per second; pack the seconds. |
| Music in the clip | The full no-music stack, word for word. |
| Image-to-video face off-model | Go back to reference-to-video as a oner on the usual sheets, or remaster the start frame first. |
| Refused at submit, or withheld after a render | Resend identical once; then change one word or one reference (`MODERATION` habits below). |

**Filter false positives on fictional original faces** (not for real people's likenesses — if the reference is a real person, do not try to bypass a block):

- Neutral saved names and THE YOUNG MAN / THE YOUNG WOMAN in the prose; real names only inside quoted dialogue.
- A recognisable-looking face held in close-up for many seconds is the usual withhold: show it in passing, from behind, partly out of frame, turned away, or in shadow, and take later reference frames only from takes that already passed.
- A host that rejects any photoreal face upload: try another host, or a faceless graphite storyboard as a blocking guide only, with the prompt forcing "full-color photorealistic live action" and forbidding the pencil look. Identity then comes from words and drifts — fine for one clip, risky across a long scene.

---

## 9. Checklist

**Before the first prompt**
- [ ] Job is clear (still, plate, start frame, one clip, or a scene).
- [ ] Identity line is locked and will be pasted exactly.
- [ ] The right sheets exist (head, body or outfit, drawn variants if needed). If not, make them first, 16:9, from clean inputs.
- [ ] For a scene: plan, camera side, and empty plates per angle, all agreeing, with the same look line.

**Each still (GenerateImage)**
- [ ] Aspect set in the tool (16:9 for video frames), not only in the words.
- [ ] References attached in order; each image's job is stated; 3–5 images is the sweet spot.
- [ ] Prompt is plain sentences, positive wording, frame-direction gaze, identity line exact, look line pasted word for word.
- [ ] Hands simple; no blush words; no named lamps; no text unless this still is a letter or sign.
- [ ] Two takes before judging; any edit goes back to the clean original.

**Each clip (GenerateVideo)**
- [ ] Mode matches the shot (image-to-video for a locked first frame; references for look guidance; first+last frame to continue a take).
- [ ] Prefer one continuous locked-off shot per call; cut a scene in the editor.
- [ ] Acting planned: state clause, cues, one tell per beat, eyes placed, lips closed between lines.
- [ ] One mover per shot, toward or away from the camera; 180-degree screen sides held; only the speaker's mouth on screen.
- [ ] Image-role sentence present (fight the frame, or reproduce it on purpose).
- [ ] Silent headroom after the last line; no-music stack and no-captions line at the end, word for word.
- [ ] Clip 2 opens on clip 1's end state; overlaps planned; prop list checked.
- [ ] Two takes per prompt; review part by part; a withhold is rerun once unchanged.

**After**
- [ ] Kept files named in story order.
- [ ] Next start frame remastered if it was grabbed from video (same light, no added contrast).
- [ ] Music, intercut audio, and trims happen in the edit, not in the generator.
