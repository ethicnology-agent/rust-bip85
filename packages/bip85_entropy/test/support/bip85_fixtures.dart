// Public interoperability fixtures shared with the Rust vector suite.

const rootFixture =
    'xprv9s21ZrQH143K2LBWUUQRFXhucrQqBpKdRRxNVq2zBqsx8HVqFk2uYo8kmbaLLHRdqtQpUm98uKfu3vca1LqdGhUtyoFnCNkfmXRyPXLjbKb';

// BIP-32 test vector 1 master public key; not an accepted private root.
const publicRootFixture =
    'xpub661MyMwAqRbcFtXgS5sYJABqqG9YLmC4Q1Rdap9gSE8NqtwybGhePY2gZ29ESFjqJoCu1Rupje8YtGqsefD265TMg7usUDFdp6W1EGMcet8';

const wifFixture = 'Kzyv4uF39d4Jrw2W7UryTHwZr1zQVNk4dAFyqE6BuMrMh1Za7uhp';

const xprvFixture =
    'xprv9s21ZrQH143K2srSbCSg4m4kLvPMzcWydgmKEnMmoZUurYuBuYG46c6P71UGXMzmriLzCCBvKQWBUv3vPB3m1SATMhp3uEjXHJ42jFg7myX';

const testnetRootFixture =
    'tprv8ZgxMBicQKsPd9R393FvRBKtvyq3RLMdkysVNFTSfpNRutEvF7Nf4YWCgmjzLeoxDKwbUrku4gFhWnAK8ZBa5kkVWSU5rjUigdBPqEuq5Ah';

const badFingerprintFixture =
    'xprv9s2SHxhPMGLugpDv9DuJB515DF7pVeWyuzZHqAwX9jJ3mYCpz7r9SrgqD9CRHHBgSYBKjrpYrSFUba6zzrptk8GgjKJutBW1XSPL7E9zGtv';

const badChildFixture =
    'xprv9s21ZrQH143K4t1V1SAWG4msZbyMviAMMyDFzMqUyCMKiMijbU24vbqx3qRvKUwZUnnv2NKepJJh6Xa8UFxvTzdc6DjbeYYic5sCu8rMZqa';

const depthFixtures = [
  'xprvHySK5RkumgnSyfqZydTC67aUP7peyXL1sCcVwYsR3vq4zuLL7RJV8EE3LcekJjwTTswdNXTzAMaC3t8EGdo5KyHNSdjS3D4gc3AsqPH1oRy',

  'xprvJ1KSwDGvyzTSqSU31cuxQFLpBLjbgFSTw6juKQk5isByRpH99hopuuoe6Bvb3gLvQaNn1bRhRPnFjMcY8zZNPPPJXHZMjYMtRmWKtTDeBcy',

  'xprvJ3CanznxCJ8ShD6W3cNiiP79yZeYNyYuzzsJhGckPoYsrjDxBzKAhbPEqmCRnckPMGovefPQgRzKQq6r1MKfSoVEbwPHRsf6FVqmwUftGFf',

  'xprvJ55ienJyQboSYyiy5bqV2WsVmnZV5hfN4tzi58VR4junHeAmEGpWVGxqbLUGXZ9rHyF5HjM7wUCP6Jb9si5xWDbAgbDD8CxJ5EBDzVLJztb',

  'xprvJ6xrWZpzcuUSQkMS7bJFLedqa1URnRmp8o87SzN5jgGgiZ7aGZKrGxYSLuk7GVZKEfgDvoJqCWQSmn5Tk4rFZdh6mF38pYFVtxWg3ScBmvN',

  'xprvJ8qzNMM1qD9SGWyu9am1enQBNEPNV9tGChFWprEkQcdb9U4PJqqC4e836V1x1RxnBN7NZsGYTYcWTFZmcRcYd3o2qts4WsYhigr86ZSVEdF',
];

const mnemonicLanguageFixtures = [
  'girl mad pet galaxy egg matter matrix prison refuse sense ordinary nose',
  'おまいり にんてい こふん き\u3099んいろ にんい せ\u3099んこ\u3099 ひめい まほう たたみ さとう さ\u3099いたく あてな',
  '분필 생활 밀리미터 차남 고객 연락 코끼리 휴일 범인 축하 예절 주먹',
  'calor bau\u0301l calor afinar oro trabajo parque osezno manejar pen\u0303o\u0301n pensar hierro',
  '色 尺 输 逐 瞧 动 闪 负 钻 孤 覆 耕',
  '擋 袖 放 潑 映 禁 巨 矮 飾 免 奴 消',
  'guerrier gambader orange panache trancher embryon pulsar insulter analyse blinder guerrier sextuple',
  'smilzo opinione settimana sfoltire sospiro maretta verace mattone larga suonare lembo rispetto',
  'daleko rotmistr legie kroupa konina pozor vklad zajet obejmout odpor dohra okouzlit',
  'rota ossada infrator diocese tedioso ciranda arroba gelo oposto veicular visto creche',
];

const mnemonicLengthFixtures = [
  'girl mad pet galaxy egg matter matrix prison refuse sense ordinary nose',
  'aerobic able grant hobby uncle boss filter auction tip exact mixed again soda race absorb',
  'near account window bike charge season chef number sketch tomorrow excuse sniff circle vital hockey outdoor supply token',
  'feed excite donkey pepper enhance box stock asset submit tomorrow quick divert frost setup cream elder unable harbor enlist fabric this',
  'puppy ocean match cereal symbol another shed magic wrap hammer bulb intact gadget divorce twin tonight reason outdoor destroy simple truth cigar social volcano',
];

const nostrFixtures = [
  (
    'ff6eb0fcdf1ef87a2a06b0d7884d495b486d0faa210e9f80f23fd649d6e114d2',
    'nsec1lahtplxlrmu852sxkrtcsn2ftdyx6ra2yy8flq8j8ltyn4hpznfq23uvqz',
  ),
  (
    '917628689652288f6983c8a01db516d0697d5198dcf9de9010597f5e322fba6e',
    'nsec1j9mzs6yk2g5g76vrezspmdgk6p5h65vcmnuaayqst9l4uv30hfhqje0jyh',
  ),
  (
    'fa2e784291b1fd347ba3624672e3090cb2cee34b8567180336e3aa290d02715b',
    'nsec1lgh8ss53k87ng7arvfr89ccfpjevac6ts4n3sqekuw4zjrgzw9dsq3uelh',
  ),
];

const entropyFixtures = [
  'efecfbccffea313214232d29e71563d941229afb4338c21f9517c41aaa0d16f00b83d2a09ef747e7a64e8e2bd5a14869e693da66ce94ac2da570ab7ee48618f7',
  '70c6e3e8ebee8dc4c0dbba66076819bb8c09672527c4277ca8729532ad711872218f826919f6b67218adde99018a6df9095ab2b58d803b5b93ec9802085a690e',
  'b78b1ee6b345eae6836c2d53d33c64cdaf9a696487be81b03e822dc84b3f1cd883d7559e53d175f243e4c349e822a957bbff9224bc5dde9492ef54e8a439f6bc8c7355b87a925a37ee405a7502991111',
];

const hexFixtures = [
  (16, '3c678a761e24067fecc41c328a3d253d'),
  (
    64,
    '492db4698cf3b73a5a24998aa3e9d7fa96275d85724a91e71aa2d645442f878555d078fd1f1f67e368976f04137b1f7a0d19232136ca50c44614af72b5582a5c',
  ),
];

const base64Fixtures = [
  (20, 'RrH7uVI0XlpddCbiuYV+'),
  (21, 'dKLoepugzdVJvdL56ogNV'),
  (
    86,
    'CWjr5L/WrSdDTlCK4oOq01Gz6jCmx3feszswVa9Yg+TiecCLZk+DOiTJM/CnNcPFkHZka7suxM0D53RpP0eNRw',
  ),
];

const base85Fixtures = [
  (10, '@;HdO2<rpP'),
  (12, '_s`{TW89)i4`'),
  (
    80,
    r'k^@w(83#3OSs+62bP*XZ`MlP7>sG_Gp19h(e@*9s#CEYCmY>doQ{d@B8o}u#Q2Q#z2#$7^fFrCH&toB6',
  ),
];
