class UserProfile {
  final String name;
  final int age;
  final String gender;

  UserProfile({
    required this.name,
    required this.age,
    required this.gender,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'age': age,
        'gender': gender,
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        name: json['name'],
        age: json['age'],
        gender: json['gender'],
  );


}
