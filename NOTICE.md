# Credits and scope

**The Bells of Saltmere** is an original 255BITS browser game and Patchling example. Edition 2 is the published campaign.

The [MIT license](LICENSE) covers the original source code, shell scripts, prompts, workflow definitions, replay patch and site code. The trained parameter bundle and accompanying measurements are included under the same license. Keep the license with redistributed code. Game illustrations, footage, recordings and marks are provided for playing, viewing and running the example. They are outside the code license. Third-party materials retain their own licenses.

## Tools and components

- [Patchling for Python](https://github.com/255BITS/patchling-py/tree/e88cbb6b85c2c2f016aa437f84862b76406394d1) produced and applied the edits. GPT-6.3 Astra authored the plans, Odin and correction proposals. The loop reserves Luna for unresolved merges.
- The interactive replay includes four unmodified modules from [Patchling for JavaScript 0.3.6](https://www.npmjs.com/package/patchling/v/0.3.6) by 255BITS. Its MIT notice is in the vendor directory alongside the modules.
- [Odin](https://github.com/odin-lang/Odin) compiled the game for freestanding WebAssembly. See the bundled [Odin license](licenses/Odin.txt) and [compiler runtime notices](licenses/compiler-rt.txt).
- [ParticleGAN](https://github.com/HyperGAN/ParticleGAN) trained the networks. [Nanoodle](https://github.com/nanoodlecom/nanoodle-py) executed the original art workflows using Nano-GPT services and local processing. External tools and model services have their own terms.
- The site uses [DM Sans](https://github.com/googlefonts/dm-fonts) from the [Patchling examples](https://github.com/255BITS/patchling-examples/tree/master/brand) and [EB Garamond](https://github.com/octaviopardo/EBGaramond12) via [Fontsource 5.3.1](https://www.npmjs.com/package/@fontsource-variable/eb-garamond/v/5.3.1). Both fonts ship with their SIL Open Font Licenses.
- The title uses [Cinzel](https://www.npmjs.com/package/@fontsource-variable/cinzel/v/5.3.1) and [Cinzel Decorative](https://www.npmjs.com/package/@fontsource/cinzel-decorative/v/5.3.1) from Fontsource. Both SIL Open Font Licenses ship in the fonts directory.
- The new cover illustration uses OpenAI image generation with the original Saltmere portraits and scenery as references. The portraits and battle previews in the commander selector come from the released game.
- The Patchling mark comes from 255BITS. No affiliation with the publishers of other strategy games is implied.

## Recordings

The films use the game's own audio and art. The trailer is a 30-second edit of the Bell Bridge recording with an end card and level adjustment. The four short, silent commander previews are excerpts of that battle. The director film shows a synchronized comparison. Farewell follows a separate run at Gull Abbey.

The spell comparison isolates the projectile renderer in two otherwise identical builds. The paired film encodes the captured frames at half speed. The viewer slows that film by half again for quarter-speed playback. Both views use the same frame and crop. The three still pairs come from the original recording.

Source code, model manifests and instructions are at [255BITS/patchling-saltmere](https://github.com/255BITS/patchling-saltmere).
