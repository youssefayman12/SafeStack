package com.example.authapp.service;

import com.example.authapp.model.User;
import com.example.authapp.repo.UserRepository;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.security.crypto.bcrypt.BCrypt;
import org.springframework.stereotype.Service;
import java.time.Duration;
import java.util.Optional;

@Service
public class AuthService {
  private final UserRepository users;
  private final StringRedisTemplate redis;

  public AuthService(UserRepository users, StringRedisTemplate redis) {
    this.users = users;
    this.redis = redis;
  }

  private String keyExists(String username){ return "user:exists:" + username; }

  public String signup(String username, String password, String confirm) {
    // Always involve Redis first
    String exists = redis.opsForValue().get(keyExists(username));
    if ("1".equals(exists)) return "Error: Username already exists!";

    if (!password.equals(confirm)) return "Error: Passwords do not match!";

    if (users.existsByUsername(username)) {
      redis.opsForValue().set(keyExists(username), "1", Duration.ofMinutes(10));
      return "Error: Username already exists!";
    }

    User u = new User();
    u.setUsername(username);
    u.setPasswordHash(BCrypt.hashpw(password, BCrypt.gensalt()));
    users.save(u);

    // Cache positive existence
    redis.opsForValue().set(keyExists(username), "1", Duration.ofMinutes(10));
    return "Welcome " + username + "!";
  }

  public String login(String username, String password) {
    // Touch Redis first (fast negative cache)
    String exists = redis.opsForValue().get(keyExists(username));
    if ("0".equals(exists)) return "Error: Invalid username or password!";

    Optional<User> u = users.findByUsername(username);
    if (u.isEmpty()) {
      redis.opsForValue().set(keyExists(username), "0", Duration.ofMinutes(10));
      return "Error: Invalid username or password!";
    }
    boolean ok = BCrypt.checkpw(password, u.get().getPasswordHash());
    if (!ok) return "Error: Invalid username or password!";

    // (Optional) place a short-lived session marker in Redis if you like
    return "Welcome back " + username + "!";
  }
}

