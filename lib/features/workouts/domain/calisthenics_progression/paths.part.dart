part of '../calisthenics_progression.dart';

const calisthenicsPaths = <CalisthenicsPath>[
  CalisthenicsPath('pull-up', 'Pull-Up', [
    CalisthenicsLevel('pull-up', 'band', 'Level I · Assisted'),
    CalisthenicsLevel('pull-up', 'bodyweight', 'Level II · Strict'),
    CalisthenicsLevel('pull-up', 'weighted', 'Level III · Weighted'),
  ]),
  CalisthenicsPath('pull-up-super-wide', 'Pull-Up · Super Wide', [
    CalisthenicsLevel(
      'assisted-pull-up-machine-super-wide',
      'machine_selectorized',
      'Level I · Machine assisted',
    ),
    CalisthenicsLevel('pull-up-super-wide', 'bodyweight', 'Level II · Strict'),
    CalisthenicsLevel('pull-up-super-wide', 'weighted', 'Level III · Weighted'),
  ]),
  CalisthenicsPath('pull-up-wide', 'Pull-Up · Wide Grip', [
    CalisthenicsLevel('pull-up-wide-grip', 'band', 'Level I · Assisted'),
    CalisthenicsLevel(
      'assisted-pull-up-machine-wide-grip',
      'machine_selectorized',
      'Level I · Machine assisted',
    ),
    CalisthenicsLevel('pull-up-wide-grip', 'bodyweight', 'Level II · Strict'),
    CalisthenicsLevel('pull-up-wide-grip', 'weighted', 'Level III · Weighted'),
  ]),
  CalisthenicsPath('pull-up-neutral', 'Pull-Up · Neutral Grip', [
    CalisthenicsLevel('pull-up-neutral-grip', 'band', 'Level I · Assisted'),
    CalisthenicsLevel(
      'assisted-pull-up-machine-neutral-grip',
      'machine_selectorized',
      'Level I · Machine assisted',
    ),
    CalisthenicsLevel(
      'pull-up-neutral-grip',
      'bodyweight',
      'Level II · Strict',
    ),
    CalisthenicsLevel(
      'pull-up-neutral-grip',
      'weighted',
      'Level III · Weighted',
    ),
  ]),
  CalisthenicsPath('push-up', 'Push-Up', [
    CalisthenicsLevel(
      'incline-push-up',
      'bodyweight',
      'Level I · Incline',
      min: 6,
      max: 12,
    ),
    CalisthenicsLevel(
      'standard-push-up',
      'bodyweight',
      'Level II · Standard',
      min: 6,
      max: 12,
    ),
    CalisthenicsLevel(
      'decline-push-up',
      'bodyweight',
      'Level III · Decline',
      min: 5,
      max: 10,
    ),
    CalisthenicsLevel(
      'archer-push-up',
      'bodyweight',
      'Level IV · Archer',
      min: 3,
      max: 6,
    ),
  ]),
  CalisthenicsPath('dip', 'Dip', [
    CalisthenicsLevel('chest-dips', 'band', 'Level I · Assisted'),
    CalisthenicsLevel('chest-dips', 'bodyweight', 'Level II · Strict'),
    CalisthenicsLevel('chest-dips', 'weighted', 'Level III · Weighted'),
  ]),
  CalisthenicsPath('ring-dip', 'Ring Dip', [
    CalisthenicsLevel('ring-dips', 'band', 'Level I · Assisted'),
    CalisthenicsLevel('ring-dips', 'bodyweight', 'Level II · Strict'),
    CalisthenicsLevel('ring-dips', 'weighted', 'Level III · Weighted'),
  ]),
  CalisthenicsPath(
    'bar-muscle-up',
    'Muscle-Up · Bar',
    [
      CalisthenicsLevel(
        'strict-muscle-up',
        'band',
        'Level I · Assisted strict',
        min: 2,
        max: 5,
      ),
      CalisthenicsLevel(
        'strict-muscle-up',
        'bodyweight',
        'Level II · Strict',
        min: 1,
        max: 3,
      ),
      CalisthenicsLevel(
        'strict-muscle-up',
        'weighted',
        'Level III · Weighted',
        min: 1,
        max: 3,
      ),
    ],
    parallelSlugs: ['kipping-muscle-up'],
    prerequisites: ['pull-up', 'chest-dips'],
  ),
  CalisthenicsPath(
    'ring-muscle-up',
    'Muscle-Up · Rings',
    [
      CalisthenicsLevel(
        'ring-muscle-up',
        'band',
        'Level I · Assisted strict',
        min: 2,
        max: 5,
      ),
      CalisthenicsLevel(
        'ring-muscle-up',
        'bodyweight',
        'Level II · Strict',
        min: 1,
        max: 3,
      ),
      CalisthenicsLevel(
        'ring-muscle-up',
        'weighted',
        'Level III · Weighted',
        min: 1,
        max: 3,
      ),
    ],
    prerequisites: ['pull-up', 'ring-dips'],
  ),
  CalisthenicsPath('handstand-push-up', 'Handstand Push-Up', [
    CalisthenicsLevel(
      'pike-push-up',
      'bodyweight',
      'Level I · Pike',
      min: 5,
      max: 8,
    ),
    CalisthenicsLevel(
      'handstand-push-up',
      'bodyweight',
      'Level II · Strict',
      min: 1,
      max: 5,
    ),
  ]),
  CalisthenicsPath('ring-row', 'Ring Row', [
    CalisthenicsLevel(
      'ring-row-feet-on-floor',
      'bodyweight',
      'Level I · Feet on floor',
      min: 6,
      max: 12,
    ),
    CalisthenicsLevel(
      'ring-row-feet-elevated',
      'bodyweight',
      'Level II · Feet elevated',
      min: 5,
      max: 10,
    ),
  ]),
  CalisthenicsPath('pistol-squat', 'Pistol Squat', [
    CalisthenicsLevel(
      'trx-assisted-pistol-squat',
      'bodyweight',
      'Level I · Assisted',
      min: 5,
      max: 8,
    ),
    CalisthenicsLevel(
      'pistol-squat',
      'bodyweight',
      'Level II · Strict',
      min: 3,
      max: 6,
    ),
    CalisthenicsLevel(
      'pistol-squat',
      'weighted',
      'Level III · Weighted',
      min: 3,
      max: 6,
    ),
  ]),
  CalisthenicsPath('ring-push-up', 'Ring Push-Up', [
    CalisthenicsLevel(
      'ring-push-up-knees',
      'bodyweight',
      'Level I · Knees',
      min: 6,
      max: 12,
    ),
    CalisthenicsLevel(
      'ring-push-up',
      'bodyweight',
      'Level II · Standard',
      min: 5,
      max: 10,
    ),
    CalisthenicsLevel(
      'ring-push-up-feet-elevated',
      'bodyweight',
      'Level III · Feet elevated',
      min: 5,
      max: 8,
    ),
  ]),
  CalisthenicsPath('l-sit', 'L-Sit · Floor', [
    CalisthenicsLevel(
      'l-sit-floor',
      'bodyweight',
      'Skill · Hold',
      min: 5,
      max: 20,
      seconds: true,
    ),
  ]),
  CalisthenicsPath('ring-l-sit', 'L-Sit · Rings', [
    CalisthenicsLevel(
      'ring-l-sit',
      'bodyweight',
      'Skill · Hold',
      min: 5,
      max: 20,
      seconds: true,
    ),
  ]),
  CalisthenicsPath('front-lever', 'Front Lever · Bar', [
    CalisthenicsLevel(
      'front-lever',
      'bodyweight',
      'Skill · Hold',
      min: 3,
      max: 15,
      seconds: true,
    ),
  ]),
  CalisthenicsPath('ring-front-lever', 'Front Lever · Rings', [
    CalisthenicsLevel(
      'ring-front-lever',
      'bodyweight',
      'Skill · Hold',
      min: 3,
      max: 15,
      seconds: true,
    ),
  ]),
  CalisthenicsPath('back-lever', 'Back Lever · Bar', [
    CalisthenicsLevel(
      'back-lever',
      'bodyweight',
      'Skill · Hold',
      min: 3,
      max: 15,
      seconds: true,
    ),
  ]),
  CalisthenicsPath('ring-back-lever', 'Back Lever · Rings', [
    CalisthenicsLevel(
      'ring-back-lever',
      'bodyweight',
      'Skill · Hold',
      min: 3,
      max: 15,
      seconds: true,
    ),
  ]),
  CalisthenicsPath('planche', 'Planche', [
    CalisthenicsLevel(
      'full-planche',
      'bodyweight',
      'Skill · Hold',
      min: 3,
      max: 10,
      seconds: true,
    ),
  ]),
];
