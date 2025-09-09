package com.example.authapp.web;

import com.example.authapp.service.AuthService;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api")
public class AuthController {
  private final AuthService auth;

  public AuthController(AuthService auth){ this.auth = auth; }

  @PostMapping("/signup")
  public AuthDtos.MessageResponse signup(@Validated @RequestBody AuthDtos.SignupRequest req){
    String msg = auth.signup(req.username, req.password, req.confirmPassword);
    return new AuthDtos.MessageResponse(msg);
  }

  @PostMapping("/login")
  public AuthDtos.MessageResponse login(@Validated @RequestBody AuthDtos.LoginRequest req){
    String msg = auth.login(req.username, req.password);
    return new AuthDtos.MessageResponse(msg);
  }
}

