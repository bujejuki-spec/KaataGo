class CustomerProfile {
  final String email;
  final String name;
  final String? phone;


  CustomerProfile({
    required this.email,
    required this.name,
    this.phone,
  });

  Map<String, dynamic> toMap() => {
        'email': email,
        'name': name,
        if (phone != null && phone!.isNotEmpty) 'phone': phone,
        // Selalu dikirim, termasuk saat null: upsert yang menghilangkan
        // kuncinya akan mempertahankan foto lama, sehingga menghapus foto
        // jadi mustahil.
      };

  factory CustomerProfile.fromMap(String email, Map<String, dynamic> map) {
    return CustomerProfile(
      email: email,
      name: map['name'] as String? ?? '',
      phone: map['phone'] as String?,
    );
  }
}
