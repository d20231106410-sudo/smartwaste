import 'waste_categories.dart';

class XaiProfile {
  final List<String> features;
  final Map<String, String> notThis;
  final String photoTip;
  final String? safety;

  const XaiProfile({
    required this.features,
    required this.notThis,
    required this.photoTip,
    this.safety,
  });
}

class XaiProfiles {
  XaiProfiles._();

  static const XaiProfile _default = XaiProfile(
    features: [],
    notThis: {},
    photoTip:
        'Take a clearer photo with one item only, good lighting and a plain background.',
  );

  static const Map<String, XaiProfile> _profiles = {
    // ================= RECYCLABLE =================
    'plastic': XaiProfile(
      features: [
        'Bottle / container shape',
        'Smooth, shiny surface',
        'See-through or bright colour',
        'Bottle cap',
        'Printed label',
      ],
      notThis: {
        'glass':
            'Not Glass because the surface looks soft and bendable, without the thick, hard reflections of glass.',
        'metal':
            'Not Metal because it does not have the silver, metallic shine of a can.',
        'paper':
            'Not Paper because the item looks rigid and waterproof, not thin and matte.',
        'nonorganic':
            'Not general rubbish because the plastic looks clean and in one piece, so it can be recycled.',
      },
      photoTip:
          'Show the whole bottle or container with its label, and empty it before scanning.',
    ),
    'paper': XaiProfile(
      features: [
        'Thin, flat sheets',
        'Printed text',
        'Matte surface',
        'Folds / creases',
        'Cardboard texture',
      ],
      notThis: {
        'plastic':
            'Not Plastic because the surface looks matte and fibrous, not shiny.',
        'nonorganic':
            'Not general rubbish because the paper looks clean and dry, so it can be recycled.',
        'organic':
            'Not Organic because it looks like processed paper, not food or leaves.',
      },
      photoTip:
          'Lay the paper or box flat so its texture and print are clearly visible.',
    ),
    'glass': XaiProfile(
      features: [
        'Transparent or tinted',
        'Strong light reflection',
        'Bottle / jar shape',
        'Thick, hard edges',
        'Metal lid',
      ],
      notThis: {
        'plastic':
            'Not Plastic because the item shows thick, hard edges and strong reflections typical of glass.',
        'metal':
            'Not Metal because you can see through the item.',
      },
      photoTip:
          'Avoid strong flash. Place the bottle on a plain background so its outline is clear.',
      safety:
          'Wrap broken glass in newspaper before disposal so collectors do not get cut.',
    ),
    'metal': XaiProfile(
      features: [
        'Silver / aluminium shine',
        'Can or tin shape',
        'Ring pull / lid',
        'Ridges on the side',
        'Printed can design',
      ],
      notThis: {
        'plastic':
            'Not Plastic because the surface has a metallic shine and a can shape.',
        'glass':
            'Not Glass because the item is not see-through.',
        'ewaste':
            'Not E-Waste because it has no screen, buttons or cables.',
      },
      photoTip:
          'Show the can from the side so the shape and opening are visible.',
    ),

    // ================= DOMESTIC =================
    'organic': XaiProfile(
      features: [
        'Natural colours',
        'Food texture',
        'Fruit / vegetable peels',
        'Leaves / plants',
        'Irregular soft shape',
      ],
      notThis: {
        'nonorganic':
            'Not Non-Organic because the item looks like pure food or plant material that can be composted.',
        'plastic':
            'Not Plastic because it looks natural, not like a manufactured container.',
        'paper':
            'Not Paper because it looks like food or plants, not printed sheets.',
      },
      photoTip:
          'Take the photo without the plastic bag or container so the food is visible.',
    ),
    'nonorganic': XaiProfile(
      features: [
        'Mixed materials',
        'Dirty or oily surface',
        'Crumpled wrappers',
        'Tissue / soft paper',
        'Styrofoam',
      ],
      notThis: {
        'plastic':
            'Not recyclable Plastic because the item looks dirty, crumpled or mixed with other materials.',
        'paper':
            'Not recyclable Paper because it looks soft, used or soiled (like tissue).',
        'organic':
            'Not Organic because it looks like packaging or man-made material, not only food or plants.',
      },
      photoTip:
          'Spread the items out a little so the AI can see what they are made of.',
    ),

    // ================= E-WASTE =================
    'ewaste': XaiProfile(
      features: [
        'Screen',
        'Cables / plugs',
        'Buttons / keys',
        'Circuit board',
        'Device casing',
      ],
      notThis: {
        'metal':
            'Not Metal because it looks like a device with electronic parts, not a simple can.',
        'plastic':
            'Not Plastic because the casing has buttons, ports or a screen inside.',
        'bulky':
            'Not Bulky because the item is small enough to carry to an e-waste collection point.',
      },
      photoTip:
          'Show the front of the device (screen or buttons) clearly.',
      safety:
          'Remove batteries and delete your personal data before disposal.',
    ),

    // ================= BULKY =================
    'bulky': XaiProfile(
      features: [
        'Large object',
        'Furniture shape',
        'Wood / cushion texture',
        'Legs or frame',
        'Fills most of the photo',
      ],
      notThis: {
        'nonorganic':
            'Not general rubbish because the item is too large for a normal bin.',
        'ewaste':
            'Not E-Waste because it does not look like an electronic device with screens or cables.',
      },
      photoTip:
          'Step back so the whole item fits in the photo.',
    ),
  };

  /// Ambil profile ikut modelLabel item (contoh: 'plastic')
  static XaiProfile of(String modelLabel) =>
      _profiles[modelLabel.trim().toLowerCase()] ?? _default;
}

/// Shortcut: item.xai
extension WasteItemXai on WasteItem {
  XaiProfile get xai => XaiProfiles.of(modelLabel);
}
