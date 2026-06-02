#!/usr/bin/env node
// jsfxr SFX CLI Generator for Fishing Game
// Usage: node gen_sfx.js <preset> <output.wav>
// Presets: pickup, laser, explosion, powerup, hit, jump, hurt, blip, click, water

const sfxr = require('./jsfxr/sfxr.js');
const fs = require('fs');

// Preset definitions (parameter overrides)
const presets = {
  // 낚시게임 특화
  cast:       {wave_type:0, p_env_attack:0.0, p_env_sustain:0.3, p_env_punch:0.1, p_env_decay:0.2, p_base_freq:0.3, p_freq_limit:0.0, p_freq_ramp:0.4, p_freq_dramp:0.0, p_vib_strength:0.0, p_vib_speed:0.0, p_arp_mod:0.0, p_arp_speed:0.0, p_duty:0.5, p_duty_ramp:0.0, p_duty_dramp:0.0, p_filt_hp:0.0, p_filt_lp:1.0, p_lpf_freq:1.0, p_lpf_ramp:0.0, p_lpf_resonance:0.0, p_hpf_freq:0.0, p_hpf_ramp:0.0, p_pha_offset:0.0, p_pha_ramp:0.0, p_repeat_speed:0.0, p_arp_range:0, p_sound_vol:0.5, p_sample_rate:44100, p_sample_size:16},
  reel_in:    {wave_type:2, p_env_attack:0.1, p_env_sustain:0.4, p_env_punch:0.0, p_env_decay:0.6, p_base_freq:0.2, p_freq_limit:0.0, p_freq_ramp:0.6, p_freq_dramp:0.0, p_vib_strength:0.2, p_vib_speed:0.5, p_arp_mod:0.0, p_arp_speed:0.0, p_duty:0.5, p_duty_ramp:0.0, p_duty_dramp:0.0, p_filt_hp:0.0, p_filt_lp:1.0, p_lpf_freq:1.0, p_lpf_ramp:0.0, p_lpf_resonance:0.0, p_hpf_freq:0.0, p_hpf_ramp:0.0, p_pha_offset:0.0, p_pha_ramp:0.0, p_repeat_speed:0.0, p_arp_range:0, p_sound_vol:0.5, p_sample_rate:44100, p_sample_size:16},
  fish_bite:  {wave_type:0, p_env_attack:0.0, p_env_sustain:0.1, p_env_punch:0.0, p_env_decay:0.3, p_base_freq:0.5, p_freq_limit:0.0, p_freq_ramp:-0.4, p_freq_dramp:0.0, p_vib_strength:0.0, p_vib_speed:0.0, p_arp_mod:0.0, p_arp_speed:0.0, p_duty:0.5, p_duty_ramp:0.0, p_duty_dramp:0.0, p_filt_hp:0.0, p_filt_lp:1.0, p_lpf_freq:1.0, p_lpf_ramp:0.0, p_lpf_resonance:0.0, p_hpf_freq:0.0, p_hpf_ramp:0.0, p_pha_offset:0.0, p_pha_ramp:0.0, p_repeat_speed:0.0, p_arp_range:0, p_sound_vol:0.5, p_sample_rate:44100, p_sample_size:16},
  fish_caught:{wave_type:2, p_env_attack:0.0, p_env_sustain:0.2, p_env_punch:0.5, p_env_decay:0.4, p_base_freq:0.3, p_freq_limit:0.0, p_freq_ramp:0.3, p_freq_dramp:0.0, p_vib_strength:0.0, p_vib_speed:0.0, p_arp_mod:1.0, p_arp_speed:0.6, p_duty:0.5, p_duty_ramp:0.0, p_duty_dramp:0.0, p_filt_hp:0.0, p_filt_lp:1.0, p_lpf_freq:1.0, p_lpf_ramp:0.0, p_lpf_resonance:0.0, p_hpf_freq:0.0, p_hpf_ramp:0.0, p_pha_offset:0.0, p_pha_ramp:0.0, p_repeat_speed:0.0, p_arp_range:2, p_sound_vol:0.5, p_sample_rate:44100, p_sample_size:16},
  line_snap:  {wave_type:3, p_env_attack:0.0, p_env_sustain:0.0, p_env_punch:0.0, p_env_decay:0.1, p_base_freq:0.8, p_freq_limit:0.0, p_freq_ramp:-0.5, p_freq_dramp:0.0, p_vib_strength:0.0, p_vib_speed:0.0, p_arp_mod:0.0, p_arp_speed:0.0, p_duty:0.5, p_duty_ramp:0.0, p_duty_dramp:0.0, p_filt_hp:0.0, p_filt_lp:1.0, p_lpf_freq:1.0, p_lpf_ramp:0.0, p_lpf_resonance:0.0, p_hpf_freq:0.0, p_hpf_ramp:0.0, p_pha_offset:0.0, p_pha_ramp:0.0, p_repeat_speed:0.0, p_arp_range:0, p_sound_vol:0.5, p_sample_rate:44100, p_sample_size:16},
  water_splash:{wave_type:1, p_env_attack:0.0, p_env_sustain:0.1, p_env_punch:0.2, p_env_decay:0.3, p_base_freq:0.1, p_freq_limit:0.0, p_freq_ramp:0.2, p_freq_dramp:0.0, p_vib_strength:0.0, p_vib_speed:0.0, p_arp_mod:0.0, p_arp_speed:0.0, p_duty:0.5, p_duty_ramp:0.0, p_duty_dramp:0.0, p_filt_hp:0.0, p_filt_lp:0.6, p_lpf_freq:0.6, p_lpf_ramp:0.0, p_lpf_resonance:0.0, p_hpf_freq:0.0, p_hpf_ramp:0.0, p_pha_offset:0.0, p_pha_ramp:0.0, p_repeat_speed:0.0, p_arp_range:0, p_sound_vol:0.5, p_sample_rate:44100, p_sample_size:16},
  // Generic
  pickup:     {wave_type:0, p_env_attack:0.0, p_env_sustain:0.0, p_env_punch:0.6, p_env_decay:0.4, p_base_freq:0.4, p_freq_limit:0.0, p_freq_ramp:0.4, p_freq_dramp:0.0, p_vib_strength:0.0, p_vib_speed:0.0, p_arp_mod:0.0, p_arp_speed:0.0, p_duty:0.5, p_duty_ramp:0.0, p_duty_dramp:0.0, p_filt_hp:0.0, p_filt_lp:1.0, p_lpf_freq:1.0, p_lpf_ramp:0.0, p_lpf_resonance:0.0, p_hpf_freq:0.0, p_hpf_ramp:0.0, p_pha_offset:0.0, p_pha_ramp:0.0, p_repeat_speed:0.0, p_arp_range:0, p_sound_vol:0.5, p_sample_rate:44100, p_sample_size:16},
  laser:      {wave_type:0, p_env_attack:0.0, p_env_sustain:0.0, p_env_punch:0.0, p_env_decay:0.2, p_base_freq:0.6, p_freq_limit:0.0, p_freq_ramp:-0.5, p_freq_dramp:0.0, p_vib_strength:0.0, p_vib_speed:0.0, p_arp_mod:0.0, p_arp_speed:0.0, p_duty:0.5, p_duty_ramp:0.0, p_duty_dramp:0.0, p_filt_hp:0.0, p_filt_lp:1.0, p_lpf_freq:1.0, p_lpf_ramp:0.0, p_lpf_resonance:0.0, p_hpf_freq:0.0, p_hpf_ramp:0.0, p_pha_offset:0.0, p_pha_ramp:0.0, p_repeat_speed:0.0, p_arp_range:0, p_sound_vol:0.5, p_sample_rate:44100, p_sample_size:16},
  explosion:  {wave_type:3, p_env_attack:0.0, p_env_sustain:0.3, p_env_punch:0.0, p_env_decay:0.2, p_base_freq:0.1, p_freq_limit:0.0, p_freq_ramp:-0.3, p_freq_dramp:0.0, p_vib_strength:0.0, p_vib_speed:0.0, p_arp_mod:0.0, p_arp_speed:0.0, p_duty:0.5, p_duty_ramp:0.0, p_duty_dramp:0.0, p_filt_hp:0.0, p_filt_lp:1.0, p_lpf_freq:1.0, p_lpf_ramp:0.0, p_lpf_resonance:0.0, p_hpf_freq:0.0, p_hpf_ramp:0.0, p_pha_offset:0.0, p_pha_ramp:0.0, p_repeat_speed:0.0, p_arp_range:0, p_sound_vol:0.5, p_sample_rate:44100, p_sample_size:16},
};

const presetName = process.argv[2];
const outfile = process.argv[3] || 'sfx_output.wav';

if (!presets[presetName]) {
  console.error('Available presets:', Object.keys(presets).join(', '));
  process.exit(1);
}

// Build params from preset
const params = new sfxr.Params();
Object.assign(params, presets[presetName]);
params.set = true;

// Generate
const sound = new sfxr.SoundEffect(params).generate();

// Decode data URI to WAV
const regex = /^data:.+\/(.+);base64,(.*)$/;
const matches = sound.dataURI.match(regex);
const buffer = Buffer.from(matches[2], 'base64');
fs.writeFileSync(outfile, buffer);
console.log(`✅ ${outfile} (${(buffer.length / 1024).toFixed(1)}KB)`);
