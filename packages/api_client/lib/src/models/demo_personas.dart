import 'package:core/core.dart';
import 'package:flutter/foundation.dart';

/// Canonical seeded demo renter persona matching `backend/app/core/seed.py`.
@immutable
class DemoRenterPersona {
  const DemoRenterPersona({
    required this.id,
    required this.email,
    required this.phone,
    required this.password,
    required this.name,
    required this.renterType,
    required this.organisationName,
    required this.profession,
    required this.gstin,
    required this.billingAddress,
    this.billingStateCode = '29',
    this.billingStateName = 'Karnataka',
    this.organisationDescription = '',
  });

  final String id;
  final String email;
  final String phone;
  final String password;
  final String name;
  final RenterType renterType;
  final String organisationName;
  final String profession;
  final String gstin;
  final String billingAddress;
  final String billingStateCode;
  final String billingStateName;
  final String organisationDescription;
}

/// Ordered 5 demo renter accounts aligned 1:1 with `DEV_RENTER_ACCOUNTS` in `seed.py`.
const List<DemoRenterPersona> kDemoRenterPersonas = <DemoRenterPersona>[
  DemoRenterPersona(
    id: 'usr-renter-001',
    email: 'renter.org@example.com',
    phone: '+919900000001',
    password: 'SjbRenter@2026!',
    name: 'Arjun Mehta',
    renterType: RenterType.externalOrganisation,
    organisationName: 'SJBIT IEEE Student Branch',
    profession: 'Chair, Student Chapter',
    gstin: '29AABCS1429B1ZS',
    billingAddress: 'BGS Health & Education City, Kengeri, Bengaluru 560060',
    organisationDescription:
        'Student-led technical chapter hosting IEEE hackathons, expos, and engineering symposia.',
  ),
  DemoRenterPersona(
    id: 'usr-renter-002',
    email: 'renter.person@example.com',
    phone: '+919900000002',
    password: 'SjbRenter@2026!',
    name: 'Ananya Rao',
    renterType: RenterType.externalIndividual,
    organisationName: 'Kengeri Fine Arts Collective',
    profession: 'Event Curator',
    gstin: '',
    billingAddress: 'No. 14, 2nd Cross, Kengeri Satellite Town, Bengaluru 560060',
    organisationDescription:
        'Independent arts and acoustic performance curator serving West Bengaluru.',
  ),
  DemoRenterPersona(
    id: 'usr-renter-003',
    email: 'renter.cse@example.com',
    phone: '+919900000003',
    password: 'SjbRenter@2026!',
    name: 'Dr. Kavitha Shetty',
    renterType: RenterType.externalOrganisation,
    organisationName: 'CSE Research & Dev Forum',
    profession: 'Faculty Convener',
    gstin: '29AABCC2233D1Z8',
    billingAddress: 'CSE Block, SJBIT Campus, Kengeri, Bengaluru 560060',
    organisationDescription:
        'Computer Science research forum organising workshops, cloud symposia, and industry roundtables.',
  ),
  DemoRenterPersona(
    id: 'usr-renter-004',
    email: 'renter.sports@example.com',
    phone: '+919900000004',
    password: 'SjbRenter@2026!',
    name: 'Vikram Hegde',
    renterType: RenterType.externalOrganisation,
    organisationName: 'Bengaluru District Sports Academy',
    profession: 'Tournament Director',
    gstin: '29AABCD3344E1Z2',
    billingAddress: 'Kanteerava Annexe, Bengaluru 560001',
    organisationDescription:
        'Regional sports academy running inter-club badminton, table tennis, and indoor championships.',
  ),
  DemoRenterPersona(
    id: 'usr-renter-005',
    email: 'renter.club@example.com',
    phone: '+919900000005',
    password: 'SjbRenter@2026!',
    name: 'Meera Kulkarni',
    renterType: RenterType.externalOrganisation,
    organisationName: 'Rotary Club of Kengeri',
    profession: 'Programme Convenor',
    gstin: '29AABCR1234F1Z5',
    billingAddress: 'No. 18, Mysore Road, Kengeri Satellite Town, Bengaluru 560060',
    organisationDescription:
        'Community service and civic leadership chapter serving West Bengaluru.',
  ),
];
