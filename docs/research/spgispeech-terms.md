# Research: SPGISpeech terms and the Phonon-2 model

**River removed Phonon-2 on 2026-12-02** ([../planning/0037_fluidaudio-engine.md](../planning/0037_fluidaudio-engine.md)), so this note is a record of why the question arose and what the sources said.

Whether the Kensho SPGISpeech dataset terms reach River, which offered Phonon-2 until 2026-12-02 (Fermion Research, CC BY 4.0) and NVIDIA Parakeet TDT v2 and downloads their weights from Hugging Face when the user picks one. Researched 2026-12-02 against the model cards and NOTICE files of Fermion Research, FluidInference and NVIDIA on Hugging Face, and Kensho's own terms text on Hugging Face and on its dataset site. Sources are numbered in §6. Anything marked **(inferred)** has no primary-source confirmation. This is a diligence note, not legal advice.

## 1. Summary

- **Phonon-2 was trained on SPGISpeech.** The model card shows it only as a benchmark column [1], but the NOTICE says: "Training audio includes CHiME-6 ... and SPGISpeech, used under Kensho's public terms" [2]. The FluidInference Core ML build that River downloads carries the same NOTICE [3].
- **The NVIDIA cards do not list SPGISpeech as training data.** On the v3 and v2 cards it appears only as an evaluation set [4][5].
- **Kensho's SPGISpeech terms are a click-through agreement for "academic research purposes and internal use only"** [6][7]. They forbid redistribution of the Content "or any portions or derivative versions thereof". They say nothing about models trained on it.
- **No publisher says that the training-data terms pass to users of the weights.** All three publishers release the weights under CC BY 4.0 alone [1][2][3][4][5].

## 2. Training data in the cards

- **Phonon-2** [1]: the card names no training set. "SPGISpeech" appears once, at line 32, as a column header of the WER table (`| Model | Download | LS clean | LS other | AMI | Earnings-22 | GigaSpeech | SPGISpeech | VoxPopuli | Average |`). The Notes section says: "Licence CC-BY-4.0, same as the original; `NOTICE` lists the changes."
- **Phonon-2 NOTICE** [2], lines 26-38, under "TRAINING DATA": "Training audio includes CHiME-6, distributed under the Creative Commons Attribution-ShareAlike 4.0 International licence (CC-BY-SA-4.0) ... and SPGISpeech, used under Kensho's public terms https://datasets.kensho.com/datasets/spgispeech". Fermion's commit that added it is titled "NOTICE carries the training-data attribution" (2026-09-29) [2].
- **Parakeet TDT 0.6B v3** [4]: "The model was trained on the combination of Granary dataset's ASR subset and in-house dataset NeMo ASR Set 3.0". The listed sets are LibriSpeech, Fisher Corpus, National Speech Corpus Part 1, VCTK, Europarl-ASR, Multilingual LibriSpeech, Mozilla Common Voice (v7.0) and AMI, plus YTC, MOSEL and YODAS (pseudo-labelled, from Granary). SPGI appears only in the eval metadata (`name: SPGI Speech` / `type: kensho/spgispeech`, lines 119-120) and as the "SPGI Speech" and "SPGI" columns of the WER tables.
- **Parakeet TDT 0.6B v2** [5]: "trained on the Granary dataset[8], consisting of approximately 120,000 hours of English speech data". The listed sets are LibriSpeech, Fisher, NSC Part 1, VCTK, VoxPopuli (English), Europarl-ASR (English), MLS English, Mozilla Common Voice (v7.0), AMI, YTC, YODAS and Librilight. SPGI appears only as an eval set (lines 102-103) and in the WER tables.
- **Limit.** Both NVIDIA lists say "including", so they are not stated to be complete. The NeMo ASR Set 3.0 page on Hugging Face cannot be read without an account [4].

## 3. Kensho's terms

- **Where they are.** The `kensho/spgispeech` dataset on Hugging Face is gated ("You need to agree to share your Hugging Face information to access this dataset"). Its licence field is `other`, and the full "Terms of Usage" text shows without logging in [6]. The URL in the NOTICE now redirects (301) to kensho.com, which lists only SPGISpeech 2.0 [9]. An archived copy (2025-08-01) of the "Kensho + S&P Global Data Sharing Agreement" from the old site has the same text as the Hugging Face terms [7]. That page said the corpus is "freely available for academic research" [7].
- **Who is bound.** The terms are accepted "By providing your electronic signature". The Content "may be accessed only by persons who have been authorized ... (in each case, an 'Authorized User')" [6].
- **Permitted use (§1.1).** "The Content is provided for academic research purposes and internal use only and must not be used to: assemble or create a database; construct or facilitate the construction of products which compete with the Content; identify or attempt to identify or contact any individual; or link to another dataset." [6][7]. The words "commercial" and "non-commercial" do not occur in §1.
- **Derivatives and redistribution (§1.1).** "You shall not modify the Content; create derivative works based on the Content, rewrite or reprocess the Content except as expressly provided herein. You must not publish, display, transfer or redistribute the Content or any portions or derivative versions thereof to anyone without prior written consent from Kensho." [6][7].
- **Trained models.** The terms do not define or mention models trained on the Content [6][7].
- **Attribution.** §1.3 requires that "any permitted reproduction and/or distribution of the Content ... shall contain such notices and/or marks as they appear in the Content". It also says "You may not use Kensho's or the third-party content providers' name or trademarks without the prior written consent of Kensho" [6]. The dataset card says "Please cite this paper", which is the SPGISpeech arXiv paper 2104.02014 [6].
- **SPGISpeech 2.0 is different** (version July 2025) [8]. These terms allow only "Noncommercial Research Uses". They extend that limit to "a model trained on the Content, or any outputs or results of a model trained on the Content". They require that "any model you make available that is trained on the Content, and the output of such model, will be provided free of charge and under terms that are no less restrictive than these terms". They also exclude "Commercial transcription or speech recognition products that compete with Kensho Services". The Phonon-2 NOTICE names "SPGISpeech" and links the v1 page, not 2.0 [2].

## 4. What the publishers say about carry-over

- **NVIDIA** [4][5]: "This model is ready for commercial/non-commercial use." "GOVERNING TERMS: Use of this model is governed by the CC-BY-4.0 license." The model-card table says "Use Case Restrictions: Abide by CC-BY-4.0 License", "Restrictions enforce dataset access during training, and dataset license constraints adhered to", and "Is there provenance for all datasets used in training? Yes".
- **Fermion Research** [2]: "These weights are therefore distributed under CC-BY-4.0." The NOTICE attributes the training data and states no use restriction on the weights.
- **FluidInference** [3]: "distributed under CC-BY-4.0, as upstream. `NOTICE` reproduces Fermion Research's change list and training-data attribution."
- None of the three says that the Kensho terms, or any other dataset terms, bind users of the weights [1]-[5].

## 5. What it means for River

**What the sources say.** Phonon-2's training audio includes SPGISpeech [2]. Kensho's terms bind the person who signed them, limit the Content to "academic research purposes and internal use only", and do not mention trained models [6][7]. Every publisher releases the weights under CC BY 4.0 alone [2][3][4]. River already reproduces the NOTICE's training-data line in `ThirdPartyNotices.txt` (lines 133-148) [10]. The NVIDIA cards do not list SPGISpeech as training data [4][5].

**What it implies (inferred).**
- River and its users never accept Kensho's terms and never receive the Content. Those terms are a contract with the signer, so on their text they do not bind River **(inferred)**.
- The open question is between Fermion and Kensho. A public CC BY model release is hard to fit inside "internal use only", and "derivative versions" is not defined [6]. If Kensho objects, the main risk to River is that the weights are withdrawn or relicensed, which would break the download. A licence claim against River itself is the smaller risk **(inferred)**.
- Free today: offering a free download of a model that its publisher releases under CC BY 4.0, with the attribution kept, matches what every publisher states **(inferred)**.
- Paid extras later: the v1 terms do not separate commercial from non-commercial use, but Kensho's current 2.0 terms show that it wants trained models to be free of charge and not used for commercial speech-recognition products [8]. The low-risk course is to keep Phonon-2 free and outside any paid tier **(inferred)**. Before charging for anything that includes it, ask Fermion Research which SPGISpeech release it used and whether Kensho consented in writing **(inferred)**.
- Parakeet TDT v2 raises no SPGISpeech question on its card [5], subject to the "including" limit in §2.

## 6. Sources

1. Fermion Research, [Phonon-2 model card](https://huggingface.co/FermionResearch/Phonon-2) (`README.md` lines 1-3, 32, 73-76; last changed 2026-10-23).
2. Fermion Research, [Phonon-2 NOTICE](https://huggingface.co/FermionResearch/Phonon-2/blob/main/NOTICE), lines 6-38 (last changed 2026-09-29); also [Phonon-2-CoreML NOTICE](https://huggingface.co/FermionResearch/Phonon-2-CoreML/blob/main/NOTICE), with the same training-data section.
3. FluidInference, [phonon-2-coreml](https://huggingface.co/FluidInference/phonon-2-coreml) card, "Licence and attribution", and its [NOTICE](https://huggingface.co/FluidInference/phonon-2-coreml/blob/main/NOTICE), which is the same as [2].
4. NVIDIA, [parakeet-tdt-0.6b-v3 model card](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3) (`README.md` lines 32-34, 119-120, 796, 810-812, 1134-1152, 1229, 1321-1341).
5. NVIDIA, [parakeet-tdt-0.6b-v2 model card](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v2) (`README.md` lines 7-9, 102-103, 175-180, 372-391, 517-537).
6. Kensho, [kensho/spgispeech](https://huggingface.co/datasets/kensho/spgispeech): the gated "Terms of Usage" (`extra_gated_prompt` from the [Hub API](https://huggingface.co/api/datasets/kensho/spgispeech)), licence `other`, last changed 2026-01-20. The card files sit behind the gate and were not read.
7. Kensho, datasets.kensho.com, Wayback copies of the [agreement chunk](http://web.archive.org/web/20250801202537/https://datasets.kensho.com/282.acdd5ae520f0c08b404e.js) (2025-08-01) and the [SPGISpeech page](http://web.archive.org/web/20260322075304/https://datasets.kensho.com/datasets/spgispeech) (2026-03-22).
8. Kensho, [kensho/SPGISpeech2.0](https://huggingface.co/datasets/kensho/SPGISpeech2.0): gated "Terms of Usage", "Version July 2025", §1.1.
9. Kensho, [kensho.com](https://kensho.com/) "Datasets" section (the [old dataset URL](https://datasets.kensho.com/datasets/spgispeech) redirects there, 301).
10. River: `Sources/River/Resources/ThirdPartyNotices.txt`, lines 16-20 and 122-148.
