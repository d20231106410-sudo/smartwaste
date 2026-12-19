import 'package:flutter/material.dart';

class WasteCategory {
  final String modelLabel; 
  final String name; 
  final String title; 
  final IconData icon;
  final Color color;
  final Color bg;
  final String binTip; 
  final String description; 
  final List<String> examples;
  final List<String> tips;
  final String xaiReason; 
  final String? videoUrl;

  const WasteCategory({
    required this.modelLabel,
    required this.name,
    required this.title,
    required this.icon,
    required this.color,
    required this.bg,
    required this.binTip,
    required this.description,
    required this.examples,
    required this.tips,
    required this.xaiReason,
    this.videoUrl,
  });

  Map<String, dynamic> toStyle() => {
        'icon': icon,
        'color': color,
        'bg': bg,
        'tip': binTip,
      };
}

class WasteCategories {
  WasteCategories._();

  static const List<WasteCategory> all = [
  
    WasteCategory(
      modelLabel: 'domestic',
      name: 'Domestic',
      title: 'Domestic Waste',
      icon: Icons.delete_outline,
      color: Color(0xFF07875B),
      bg: Color(0xFFE8F4EC),
      binTip: 'Place in the general waste bin (black bin).',
      description:
          'Everyday household waste that cannot be recycled or composted. These items go to landfill, so try to reduce them.',
      examples: [
        'Used tissues',
        'Disposable diapers',
        'Dirty food packaging',
        'Styrofoam',
        'Snack wrappers',
      ],
      tips: [
        'Use reusable bags and containers to reduce domestic waste.',
        'Buy in bulk to reduce packaging waste.',
        'Tie your rubbish bag tightly to avoid pests and bad smell.',
        'Dirty or oily packaging cannot be recycled — put it in the general bin.',
        'Avoid single-use items like plastic cutlery and straws.',
      ],
      xaiReason:
          'Items in this category usually show mixed, soiled or non-recyclable materials such as tissue, wrappers or dirty packaging.',
    ),
    WasteCategory(
      modelLabel: 'recyclable',
      name: 'Recyclable',
      title: 'Recyclable Waste',
      icon: Icons.recycling,
      color: Color(0xFF059669),
      bg: Color(0xFFDCF5E8),
      binTip: 'Clean and place in the recycling bin.',
      description:
          'Materials that can be processed into new products instead of going to landfill.',
      examples: [
        'Plastic bottles',
        'Glass bottles and jars',
        'Aluminium cans',
        'Paper and newspaper',
        'Cardboard boxes',
      ],
      tips: [
        'Rinse containers before recycling — dirty items are often rejected.',
        'Flatten cardboard boxes to save space in recycling bins.',
        'Remove plastic caps from bottles before recycling glass.',
        'Bring plastic bags to supermarket drop-off points, not the recycling bin.',
        'Check the recycling symbol number on plastic — 1 and 2 are widely accepted.',
      ],
      xaiReason:
          'Items in this category usually show clean, single-material shapes like bottles, cans, paper or cardboard.',
    ),
    WasteCategory(
      modelLabel: 'bulky',
      name: 'Bulky',
      title: 'Bulky Waste',
      icon: Icons.weekend_outlined,
      color: Color(0xFFD97706),
      bg: Color(0xFFFFF0DB),
      binTip: 'Schedule a bulky waste collection with your local council.',
      description:
          'Large or heavy items that are too big for normal rubbish bins or collection.',
      examples: [
        'Old sofas and chairs',
        'Mattresses',
        'Wardrobes and cabinets',
        'Tables',
        'Large wooden items',
      ],
      tips: [
        'Check if bulky items can be donated to charity before throwing.',
        'Some furniture can be repaired and resold — check local upcycling groups.',
        'Contact your local council for bulky waste collection days.',
        'Disassemble large items to make transport easier.',
        'Old mattresses can be recycled — look for mattress recycling programmes.',
      ],
      xaiReason:
          'Items in this category usually show a large object with furniture-like shape, such as wood, cushions or a frame.',
    ),
    WasteCategory(
      modelLabel: 'ewaste',
      name: 'E-Waste',
      title: 'E-Waste',
      icon: Icons.devices_outlined,
      color: Color(0xFF7C3AED),
      bg: Color(0xFFECE8FA),
      binTip: 'Never throw in regular bins. Bring to an e-waste collection point.',
      description:
          'Old or broken electronic devices and accessories. They contain toxic materials and valuable metals.',
      examples: [
        'Mobile phones',
        'Laptops and computers',
        'Chargers and cables',
        'Keyboards and mouse',
        'Small appliances',
      ],
      tips: [
        'Never throw e-waste in regular bins — it contains lead and mercury.',
        'Many electronics stores accept old devices for safe recycling.',
        'Factory reset and remove personal data before disposal.',
        'Old phones can be donated to schools or NGOs.',
        'Remove batteries and dispose of them as hazardous waste.',
      ],
      xaiReason:
          'Items in this category usually show electronic features such as screens, cables, buttons or circuit boards.',
    ),

  ];

  static WasteCategory get fallback => all.first; // Domestic

  static WasteCategory? fromModelLabel(String label) {
    final l = label.trim().toLowerCase();
    for (final c in all) {
      if (c.modelLabel == l) return c;
    }
    return null;
  }

  static WasteCategory byName(String? name) {
    if (name == null) return fallback;
    final n = name.trim().toLowerCase();
    for (final c in all) {
      if (c.name.toLowerCase() == n || c.modelLabel == n) return c;
    }
    return fallback;
  }

  static List<String> get names => all.map((c) => c.name).toList();
}



class WasteItem {
  final String modelLabel;
  final String name; 
  final String categoryLabel; 
  final IconData icon;
  final String binTip; 
  final String xaiReason; 

  const WasteItem({
    required this.modelLabel,
    required this.name,
    required this.categoryLabel,
    required this.icon,
    required this.binTip,
    required this.xaiReason,
  });

  WasteCategory get category =>
      WasteCategories.fromModelLabel(categoryLabel) ?? WasteCategories.fallback;
}

class WasteItems {
  WasteItems._();

  static const List<WasteItem> all = [
    WasteItem(
      modelLabel: 'plastic',
      name: 'Plastic',
      categoryLabel: 'recyclable',
      icon: Icons.local_drink_outlined,
      binTip: 'Empty and rinse, remove the cap, then put it in the recycling bin.',
      xaiReason:
          'The item looks like plastic: smooth or shiny surface, bottle or container shape, often see-through or brightly coloured.',
    ),
    WasteItem(
      modelLabel: 'paper',
      name: 'Paper',
      categoryLabel: 'recyclable',
      icon: Icons.description_outlined,
      binTip: 'Keep it dry and clean, then put it in the recycling bin.',
      xaiReason:
          'The item looks like paper: thin, flat sheets with printed text or a matte surface.',
    ),
    WasteItem(
      modelLabel: 'glass',
      name: 'Glass',
      categoryLabel: 'recyclable',
      icon: Icons.wine_bar_outlined,
      binTip: 'Rinse and remove the lid. Wrap broken glass before disposal.',
      xaiReason:
          'The item looks like glass: transparent or tinted with light reflections, bottle or jar shape.',
    ),
    WasteItem(
      modelLabel: 'metal',
      name: 'Metal',
      categoryLabel: 'recyclable',
      icon: Icons.takeout_dining_outlined,
      binTip: 'Rinse cans and flatten them if possible, then put in the recycling bin.',
      xaiReason:
          'The item looks like metal: shiny silver or aluminium surface, can or tin shape.',
    ),

    WasteItem(
      modelLabel: 'organic',
      name: 'Organic',
      categoryLabel: 'domestic',
      icon: Icons.eco_outlined,
      binTip: 'Put in the general waste bin, or compost it at home if you can.',
      xaiReason:
          'The item looks organic: food leftovers, fruit or vegetable peels, or plant material with natural colours and soft texture.',
    ),
    WasteItem(
      modelLabel: 'nonorganic',
      name: 'Non-Organic',
      categoryLabel: 'domestic',
      icon: Icons.delete_outline,
      binTip: 'Put in the general waste bin (black bin) and tie the bag tightly.',
      xaiReason:
          'The item looks like general rubbish: mixed, dirty or crumpled materials such as tissue, wrappers or soiled packaging.',
    ),

    WasteItem(
      modelLabel: 'ewaste',
      name: 'Electronic Item',
      categoryLabel: 'ewaste',
      icon: Icons.devices_outlined,
      binTip: 'Never throw in regular bins. Bring it to an e-waste collection point.',
      xaiReason:
          'The item looks electronic: screen, buttons, cables, plugs or a device casing.',
    ),

    WasteItem(
      modelLabel: 'bulky',
      name: 'Bulky Item',
      categoryLabel: 'bulky',
      icon: Icons.weekend_outlined,
      binTip: 'Schedule a bulky waste collection with your local council.',
      xaiReason:
          'The item looks large and heavy: furniture shape with a frame, legs, wood or cushions.',
    ),
  ];

  static WasteItem? fromModelLabel(String label) {
    final l = label.trim().toLowerCase();
    for (final i in all) {
      if (i.modelLabel == l) return i;
    }
    return null;
  }

  static WasteItem get fallback => all.firstWhere((i) => i.modelLabel == 'nonorganic');
}